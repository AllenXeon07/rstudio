# Jena temperature forecasting: Scenario 2 (Conv1D and Conv1D + recurrent models)
# Run in a Keras-enabled R session or Google Colab (R runtime): source("jena_temperature.R")
# Environment switches: JENA_MODE=quick|full, JENA_MODELS=cnn_book,gru,...,
# JENA_SEEDS=2018,2019,2020, JENA_PACF=none|top, JENA_EPOCHS=20.

ensure_packages <- function() {
  needed <- c("keras3", "tensorflow", "ggplot2")
  missing <- needed[!needed %in% rownames(installed.packages())]
  if (length(missing)) install.packages(missing, quiet = TRUE)
  invisible(lapply(needed, library, character.only = TRUE))
}
ensure_packages()
options(keras.view_metrics = FALSE)

mode <- Sys.getenv("JENA_MODE", "quick")
stopifnot(mode %in% c("quick", "full"))
cfg <- list(
  lookback = 720L, delay = 141L, step = 3L, batch_size = 128L,
  epochs = as.integer(Sys.getenv("JENA_EPOCHS", if (mode == "quick") "5" else "20")),
  train_steps = as.integer(Sys.getenv("JENA_TRAIN_STEPS", if (mode == "quick") "100" else "500")),
  val_steps = if (mode == "quick") 100L else 500L,
  patience = if (mode == "quick") 2L else 4L,
  seeds = as.integer(strsplit(Sys.getenv("JENA_SEEDS", "2018,2019,2020"), ",")[[1]]),
  pacf = Sys.getenv("JENA_PACF", "none")
)
out <- Sys.getenv("JENA_OUTPUT", "jena-temperature/results")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
save_csv <- function(x, name) write.csv(x, file.path(out, paste0(name, ".csv")), row.names = FALSE)
save_plot <- function(p, name, width = 11, height = 6) {
  ggplot2::ggsave(file.path(out, paste0(name, ".png")), p, width = width, height = height, dpi = 150, bg = "white")
}

# The official archive is cached locally after the first run.
archive <- "jena-temperature/results/jena_climate_2009_2016.csv.zip"
csv_path <- "jena-temperature/results/jena_climate_2009_2016.csv"
if (!file.exists(csv_path)) {
  if (!file.exists(archive)) download.file("https://s3.amazonaws.com/keras-datasets/jena_climate_2009_2016.csv.zip", archive, mode = "wb", quiet = FALSE)
  utils::unzip(archive, exdir = dirname(csv_path))
}
raw <- read.csv(csv_path, check.names = FALSE)
values <- as.matrix(raw[, -1])
storage.mode(values) <- "double"
temperature_col <- match("T (degC)", colnames(raw)) - 1L # index after dropping date
stopifnot(!is.na(temperature_col), nrow(values) > 420000)

# Fit scaling only on the training interval: no validation/test information leaks into inputs.
train_end <- 200000L; val_end <- 300000L
mean_train <- colMeans(values[seq_len(train_end), , drop = FALSE])
sd_train <- apply(values[seq_len(train_end), , drop = FALSE], 2, sd)
data <- sweep(sweep(values, 2, mean_train, "-"), 2, sd_train, "/")

# PACF is diagnostic first. The raw sequence already contains all these lags, so adding
# PACF channels is deliberately optional and evaluated as an ablation, not assumed useful.
pacf_fit <- pacf(values[seq_len(train_end), temperature_col], lag.max = 288, plot = FALSE)
pacf_table <- data.frame(lag = as.numeric(pacf_fit$lag), pacf = as.numeric(pacf_fit$acf))
save_csv(pacf_table, "pacf_temperature")
pacf_lags <- integer()
if (cfg$pacf == "top") {
  pacf_lags <- sort(as.integer(pacf_table$lag[order(abs(pacf_table$pacf), decreasing = TRUE)][seq_len(8)]))
}
save_csv(data.frame(lag = pacf_lags), "selected_pacf_lags")

add_pacf_channels <- function(x, lags) {
  if (!length(lags)) return(x)
  n <- nrow(x); extra <- sapply(lags, function(lag) {
    x[pmax(seq_len(n) - lag, 1L), temperature_col]
  })
  cbind(x, extra)
}
data <- add_pacf_channels(data, pacf_lags)
n_features <- ncol(data)

# Infinite generator. Targets are the standardized temperature at the requested horizon.
make_generator <- function(min_index, max_index, shuffle) {
  # `max_index` denotes the end of a split; rows are reduced by delay so a
  # target never crosses from train/validation into the next chronological split.
  if (is.null(max_index)) max_index <- nrow(data) - cfg$delay else max_index <- max_index - cfg$delay
  i <- min_index + cfg$lookback
  function() {
    if (shuffle) {
      rows <- sample.int(max_index - min_index - cfg$lookback + 1L, cfg$batch_size, replace = TRUE) + min_index + cfg$lookback - 1L
    } else {
      if (i > max_index) i <<- min_index + cfg$lookback
      rows <- i:min(i + cfg$batch_size - 1L, max_index); i <<- max(rows) + 1L
    }
    samples <- array(0, dim = c(length(rows), cfg$lookback %/% cfg$step, n_features))
    for (j in seq_along(rows)) samples[j, , ] <- data[seq(rows[j] - cfg$lookback, rows[j] - 1L, by = cfg$step), , drop = FALSE]
    list(samples, data[rows + cfg$delay, temperature_col])
  }
}
train_gen <- make_generator(1L, train_end, TRUE)
new_val_gen <- function() make_generator(train_end + 1L, val_end, FALSE)
new_test_gen <- function() make_generator(val_end + 1L, NULL, FALSE)

# Baseline: predict the last observed temperature. MAE is in standardized degrees C.
val_steps <- if (mode == "full") ceiling((val_end - cfg$delay - (train_end + 1L + cfg$lookback) + 1L) / cfg$batch_size) else cfg$val_steps
test_steps <- if (mode == "full") ceiling((nrow(data) - cfg$delay - (val_end + 1L + cfg$lookback) + 1L) / cfg$batch_size) else cfg$val_steps
baseline_mae <- function(generator, steps, seasonal = FALSE) {
  errors <- unlist(lapply(seq_len(steps), function(i) { b <- generator(); pos <- dim(b[[1]])[2] - if (seasonal) 48L else 0L; abs(b[[2]] - b[[1]][, pos, temperature_col]) }))
  mean(errors)
}
baselines <- data.frame(split = "validation", baseline = c("persistence", "daily"), mae = c(baseline_mae(new_val_gen(), val_steps), baseline_mae(new_val_gen(), val_steps, TRUE)))
if (Sys.getenv("JENA_VALIDATION_ONLY", "false") != "true") {
  baselines <- rbind(baselines, data.frame(split = "test", baseline = c("persistence", "daily"), mae = c(baseline_mae(new_test_gen(), test_steps), baseline_mae(new_test_gen(), test_steps, TRUE))))
}
save_csv(baselines, "baseline")
write.csv(data.frame(temperature_mean = mean_train[temperature_col], temperature_sd = sd_train[temperature_col]), file.path(out, "temperature_scaling.csv"), row.names = FALSE)

# Each evaluation starts at the same row and consumes exactly the same batches.
fixed_mae <- function(model, generator, steps) {
  mean(unlist(lapply(seq_len(steps), function(i) {
    b <- generator()
    abs(as.numeric(predict_on_batch(model, b[[1]])) - b[[2]])
  })))
}

compile_model <- function(model) {
  model |> compile(optimizer = optimizer_rmsprop(learning_rate = 1e-3), loss = "mae", metrics = "mae", jit_compile = FALSE)
  model
}
input_shape <- c(cfg$lookback %/% cfg$step, n_features)
build_model <- function(id) {
  activation <- if (grepl("gelu", id)) "gelu" else "relu"
  units <- if (grepl("64", id)) 64L else 32L
  if (id == "cnn_book") return(keras_model_sequential(input_shape = input_shape) |>
    layer_conv_1d(32, 5, activation = "relu") |> layer_max_pooling_1d(3) |>
    layer_conv_1d(32, 5, activation = "relu") |> layer_max_pooling_1d(3) |>
    layer_conv_1d(32, 5, activation = "relu") |> layer_global_max_pooling_1d() |> layer_dense(1) |> compile_model())
  if (id == "cnn_k7_gelu") return(keras_model_sequential(input_shape = input_shape) |>
    layer_conv_1d(32, 7, activation = "gelu", padding = "same") |> layer_max_pooling_1d(3) |>
    layer_conv_1d(64, 7, activation = "gelu", padding = "same") |> layer_global_average_pooling_1d() |> layer_dense(1) |> compile_model())
  if (id == "rnn32") return(keras_model_sequential(input_shape = input_shape) |> layer_simple_rnn(32, dropout = .1) |> layer_dense(1) |> compile_model())
  if (id == "gru_book") return(keras_model_sequential(input_shape = input_shape) |> layer_gru(32, dropout = .1, recurrent_dropout = .5) |> layer_dense(1) |> compile_model())
  if (id == "cnn_gru_book") return(keras_model_sequential(input_shape = input_shape) |> layer_conv_1d(32, 5, activation = "relu") |> layer_max_pooling_1d(3) |> layer_conv_1d(32, 5, activation = "relu") |> layer_gru(32, dropout = .1, recurrent_dropout = .5) |> layer_dense(1) |> compile_model())
  if (grepl("^cnn_k[3579]_(relu|gelu)$", id)) {
    k <- as.integer(sub("^cnn_k([3579])_.*", "\\1", id))
    return(keras_model_sequential(input_shape = input_shape) |> layer_conv_1d(32, k, activation = activation, padding = "same") |> layer_max_pooling_1d(3) |> layer_conv_1d(32, k, activation = activation, padding = "same") |> layer_global_max_pooling_1d() |> layer_dense(1) |> compile_model())
  }
  if (grepl("^lstm", id)) return(keras_model_sequential(input_shape = input_shape) |> layer_lstm(units, dropout = .1) |> layer_dense(1) |> compile_model())
  if (grepl("^gru", id)) return(keras_model_sequential(input_shape = input_shape) |> layer_gru(units, dropout = .1) |> layer_dense(1) |> compile_model())
  if (grepl("^cnn_gru", id)) return(keras_model_sequential(input_shape = input_shape) |>
    layer_conv_1d(32, 5, activation = activation) |> layer_max_pooling_1d(3) |>
    layer_conv_1d(32, 5, activation = activation) |> layer_gru(units, dropout = .1) |> layer_dense(1) |> compile_model())
  if (id == "tcn") return(keras_model_sequential(input_shape = input_shape) |>
    layer_conv_1d(32, 3, padding = "causal", dilation_rate = 1, activation = "relu") |>
    layer_conv_1d(32, 3, padding = "causal", dilation_rate = 2, activation = "relu") |>
    layer_conv_1d(32, 3, padding = "causal", dilation_rate = 4, activation = "relu") |>
    layer_conv_1d(32, 3, padding = "causal", dilation_rate = 8, activation = "relu") |>
    layer_flatten() |> layer_dense(1) |> compile_model())
  if (id == "transformer") {
    inputs <- layer_input(shape = input_shape)
    x <- inputs |> layer_dense(32)
    attention <- layer_multi_head_attention(num_heads = 2, key_dim = 16, dropout = .1)(query = x, value = x)
    x <- layer_add(list(x, attention)) |> layer_layer_normalization()
    ff <- x |> layer_dense(64, activation = "gelu") |> layer_dense(32)
    x <- layer_add(list(x, ff)) |> layer_layer_normalization() |> layer_global_average_pooling_1d() |> layer_dropout(.1) |> layer_dense(1)
    return(keras_model(inputs, x) |> compile_model())
  }
  stop("Unknown model id: ", id)
}

models <- c("cnn_book", "cnn_k7_gelu", "rnn32", "lstm32", "lstm64", "gru32", "gru64", "cnn_gru32", "cnn_gru64", "cnn_gru32_gelu", "tcn", "transformer", "gru_book", "cnn_gru_book", "cnn_k3_relu", "cnn_k5_relu", "cnn_k7_relu", "cnn_k9_relu", "cnn_k5_gelu")
requested <- Sys.getenv("JENA_MODELS", "")
if (nzchar(requested)) models <- intersect(models, strsplit(requested, ",")[[1]])
stopifnot(length(models) > 0)

run_one <- function(id, seed) {
  clear_session(); set_random_seed(seed)
  model <- build_model(id)
  started <- proc.time()[["elapsed"]]; epoch_time <- numeric()
  timer <- callback_lambda(on_epoch_begin = function(epoch, logs) started <<- proc.time()[["elapsed"]],
                           on_epoch_end = function(epoch, logs) epoch_time <<- c(epoch_time, proc.time()[["elapsed"]] - started))
  val_losses <- numeric(); best_loss <- Inf; best_weights <- NULL; stale <- 0L
  validation_callback <- callback_lambda(on_epoch_end = function(epoch, logs) {
    loss <- fixed_mae(model, new_val_gen(), val_steps)
    val_losses <<- c(val_losses, loss)
    message(sprintf("fixed validation MAE: %.4f", loss))
    if (loss < best_loss) { best_loss <<- loss; best_weights <<- get_weights(model); stale <<- 0L }
    else { stale <<- stale + 1L; if (stale >= cfg$patience) model$stop_training <- TRUE }
  })
  history <- fit(model, train_gen, steps_per_epoch = cfg$train_steps, epochs = cfg$epochs,
                 callbacks = list(validation_callback, timer), verbose = 2)
  metrics <- lapply(history$metrics, as.numeric)
  hist <- data.frame(model_id = id, seed = seed, epoch = seq_along(metrics$loss), loss = metrics$loss,
                     val_loss = val_losses, seconds = epoch_time)
  list(history = hist, validation = data.frame(model_id = id, seed = seed, best_val_mae = min(val_losses),
       best_epoch = which.min(val_losses), seconds = sum(epoch_time)))
}

if (Sys.getenv("JENA_DEFINITIONS_ONLY", "false") != "true") {
all_runs <- list(); all_validation <- list()
for (id in models) for (seed in cfg$seeds) {
  message(sprintf("%s / seed %s", id, seed))
  one <- run_one(id, seed)
  all_runs[[paste(id, seed)]] <- one$history; all_validation[[paste(id, seed)]] <- one$validation
  save_csv(do.call(rbind, all_runs), "training_history_partial")
  save_csv(do.call(rbind, all_validation), "validation_results_partial")
}
history <- do.call(rbind, all_runs); validation <- do.call(rbind, all_validation)
validation_summary <- do.call(rbind, lapply(split(validation, validation$model_id), function(x) data.frame(model_id = x$model_id[1],
  val_mae_mean = mean(x$best_val_mae), val_mae_sd = sd(x$best_val_mae), selected_epochs = as.integer(round(median(x$best_epoch))), seconds_mean = mean(x$seconds))))
validation_summary <- validation_summary[order(validation_summary$val_mae_mean), ]; rownames(validation_summary) <- NULL
selected <- validation_summary[1, , drop = FALSE]
save_csv(history, "training_history"); save_csv(validation, "validation_results"); save_csv(validation_summary, "validation_summary"); save_csv(selected, "selected_model")

# Exploratory sweeps can stop at validation to avoid repeatedly inspecting test.
if (Sys.getenv("JENA_VALIDATION_ONLY", "false") != "true") {
# The test set is used only here, after selecting one configuration from validation.
final_train_gen <- make_generator(1L, val_end, TRUE)
final_rows <- lapply(cfg$seeds, function(seed) {
  clear_session(); set_random_seed(seed)
  model <- build_model(selected$model_id)
  started <- proc.time()[["elapsed"]]
  fit(model, final_train_gen, steps_per_epoch = cfg$train_steps, epochs = selected$selected_epochs, verbose = 2)
  score <- fixed_mae(model, new_test_gen(), test_steps)
  data.frame(model_id = selected$model_id, seed = seed, test_mae = score,
             epochs = selected$selected_epochs, seconds = proc.time()[["elapsed"]] - started)
})
tests <- do.call(rbind, final_rows)
test_summary <- data.frame(model_id = selected$model_id, test_mae_mean = mean(tests$test_mae),
  test_mae_sd = sd(tests$test_mae), epochs = selected$selected_epochs, seconds_mean = mean(tests$seconds))
save_csv(tests, "test_results"); save_csv(test_summary, "test_summary")
}
save_plot(ggplot(history, aes(epoch, val_loss, colour = model_id)) + geom_line(aes(group = interaction(model_id, seed)), alpha = .45) + stat_summary(aes(group = model_id), fun = mean, geom = "line", linewidth = 1) + labs(title = "Validation MAE", x = "Epoch", y = "Standardized MAE", colour = "Model") + theme_bw(base_size = 12), "validation_curves")
save_plot(ggplot(validation_summary, aes(reorder(model_id, val_mae_mean), val_mae_mean)) + geom_point(size = 3, colour = "#0F7DC1") + geom_errorbar(aes(ymin = val_mae_mean - val_mae_sd, ymax = val_mae_mean + val_mae_sd), width = .15) + coord_flip() + labs(title = "Validation MAE by model", x = NULL, y = "Standardized MAE") + theme_bw(base_size = 12), "comparison")
writeLines(capture.output(sessionInfo()), file.path(out, "session-info.txt"))
message("Done. Results are in ", normalizePath(out))
}
