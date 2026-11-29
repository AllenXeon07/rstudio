# Monthly prices are in US cents per pound. All row indices below follow the lagged series.
lag_names <- paste0("lag", 1:4)
development_rows <- 1:170
test_rows <- 171:176
fold_cutoffs <- c(152L, 158L, 164L)
experiment_seeds <- 2018:2020
activations <- c("logistic", "tanh", "Gompertz")

load_chicken <- function() {
  series <- astsa::chicken
  stopifnot(
    inherits(series, "ts"), length(series) == 180L,
    all(start(series) == c(2001, 8)), all(end(series) == c(2016, 7)),
    frequency(series) == 12, all(is.finite(series)), all(series > 0)
  )
  first_month <- start(series)
  origin <- as.Date(sprintf("%04d-%02d-01", first_month[1L], first_month[2L]))
  month <- seq(origin, by = "month", length.out = length(series))
  prices <- as.numeric(series)
  indexed <- zoo::as.zoo(series)
  lagged <- vapply(1:4, function(k) {
    lag <- quantmod::Lag(indexed, k = k)
    expected <- c(rep(NA_real_, k), head(prices, -k))
    stopifnot(identical(zoo::index(lag), zoo::index(indexed)),
              identical(as.numeric(lag), expected))
    as.numeric(lag)
  }, numeric(length(series)))
  colnames(lagged) <- lag_names
  data <- data.frame(date = month, price = prices, log_price = log(prices), log(lagged))
  complete <- complete.cases(data)
  stopifnot(identical(which(!complete), 1:4), sum(complete) == 176L)
  rownames(data) <- NULL
  list(raw = data[c("date", "price")], lagged = data[complete, , drop = FALSE])
}

fit_price_scale <- function(data, rows) {
  limits <- range(as.matrix(data[rows, c(lag_names, "log_price")]))
  span <- diff(limits)
  if (!is.finite(span) || span <= 0) {
    stop("Log-price scaling requires a finite, positive training range.")
  }
  list(min = limits[1L], span = span)
}

input_array <- function(data, rows, scale) {
  features <- as.matrix(data[rows, lag_names, drop = FALSE])
  scaled <- (features - scale$min) / scale$span
  array(scaled, dim = c(1L, length(rows), length(lag_names)))
}

unscale_price <- function(scaled, scale) {
  exp(scaled * scale$span + scale$min)
}

ape_pct <- function(actual, predicted) {
  if (!length(actual) || length(actual) != length(predicted)) {
    stop("MAPE requires nonempty actual and predicted vectors of equal length.")
  }
  if (any(!is.finite(actual)) || any(actual <= 0) || any(!is.finite(predicted))) {
    stop("MAPE requires positive, finite actual prices and finite predictions.")
  }
  100 * abs((actual - predicted) / actual)
}

rnn_config <- function(config_id, architecture, learning_rate, epochs, activation) {
  data.frame(config_id, architecture, learning_rate, epochs, activation)
}

book_configs <- rbind(
  rnn_config("model_1", "3", 0.05, 500L, "logistic"),
  rnn_config("model_2", "3+2", 0.05, 500L, "logistic"),
  rnn_config("monthly_refit", "2", 0.05, 500L, "logistic")
)

hidden_nodes <- function(architecture) {
  as.integer(strsplit(architecture, "+", fixed = TRUE)[[1L]])
}

config_grid <- function() {
  grid <- expand.grid(
    architecture = c("3", "3+2"), learning_rate = c(0.01, 0.05),
    epochs = c(250L, 500L), activation = activations,
    KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE
  )
  cbind(config_id = sprintf("C%02d", seq_len(nrow(grid))), grid)
}

fit_rnn <- function(data, rows, scale, config, seed) {
  features <- input_array(data, rows, scale)
  target <- (data$log_price[rows] - scale$min) / scale$span
  set.seed(seed)
  model <- rnn::trainr(
    Y = array(target, dim = c(1L, length(rows), 1L)), X = features,
    learningrate = config$learning_rate, learningrate_decay = 1, momentum = 0,
    hidden_dim = hidden_nodes(config$architecture), network_type = "rnn",
    numepochs = config$epochs, sigmoid = config$activation, use_bias = FALSE,
    batch_size = 1, seq_to_seq_unsync = FALSE, update_rule = "sgd",
    epoch_function = list(rnn::epoch_annealing), loss_function = rnn::loss_L1
  )
  if (length(model$error) != config$epochs || any(!is.finite(model$error))) {
    stop("Training did not produce a finite loss for every epoch.")
  }
  model
}

predict_sequence <- function(model, data, rows, scale) {
  output <- as.numeric(rnn::predictr(model, input_array(data, rows, scale)))
  if (length(output) != length(rows) || any(!is.finite(output))) {
    stop("Prediction must return one finite value for every input month.")
  }
  output
}

forecast_one_step <- function(model, data, rows, scale) {
  predictions <- vapply(rows, function(month) {
    # Warm up the recurrent state with the predictors available through this month.
    tail(predict_sequence(model, data, seq_len(month), scale), 1L)
  }, numeric(1))
  unscale_price(predictions, scale)
}

validation_folds <- function(data) {
  do.call(rbind, lapply(seq_along(fold_cutoffs), function(fold) {
    cutoff <- fold_cutoffs[fold]
    data.frame(
      fold = fold, train_n = cutoff, train_end = data$date[cutoff],
      validation_start = data$date[cutoff + 1L], validation_end = data$date[cutoff + 6L]
    )
  }))
}

validate_candidate <- function(candidate, development, grid, folds, scales, directory) {
  config <- grid[candidate, , drop = FALSE]
  trials <- vector("list", length(fold_cutoffs) * length(experiment_seeds))
  i <- 0L
  for (fold in seq_along(fold_cutoffs)) {
    cutoff <- fold_cutoffs[fold]
    train <- seq_len(cutoff)
    validate <- cutoff + 1:6
    scale <- scales[[fold]]
    for (seed in experiment_seeds) {
      started <- proc.time()[["elapsed"]]
      warnings <- character()
      score <- tryCatch(withCallingHandlers({
        model <- fit_rnn(development, train, scale, config, seed)
        prediction <- forecast_one_step(model, development, validate, scale)
        mean(ape_pct(development$price[validate], prediction))
      }, warning = function(warning) {
        warnings <<- c(warnings, conditionMessage(warning))
        invokeRestart("muffleWarning")
      }), error = identity)
      ok <- is.numeric(score) && is.finite(score)
      detail <- if (inherits(score, "error")) conditionMessage(score) else
        if (!ok) "Non-finite validation MAPE" else paste(unique(warnings), collapse = " | ")
      i <- i + 1L
      trials[[i]] <- cbind(config, folds[fold, , drop = FALSE], data.frame(
        seed = seed, mape_pct = if (ok) score else NA_real_,
        status = if (ok) "ok" else "failed", detail = detail,
        elapsed_seconds = proc.time()[["elapsed"]] - started
      ))
    }
  }
  rows <- do.call(rbind, trials)
  saveRDS(rows, file.path(directory, paste0(config$config_id, ".rds")))
  message(sprintf("Validation complete | %s | %s | %d/%d valid fits",
                  config$config_id, config$activation, sum(rows$status == "ok"), nrow(rows)))
  rows
}

run_validation <- function(development, directory, script) {
  stopifnot(nrow(development) == length(development_rows))
  grid <- config_grid()
  folds <- validation_folds(development)
  scales <- lapply(fold_cutoffs, function(cutoff) fit_price_scale(development, seq_len(cutoff)))
  cores <- parallel::detectCores(logical = FALSE)
  workers <- if (is.na(cores)) 1L else max(1L, min(8L, cores - 2L))
  message(sprintf("Validating %d configurations on %d worker(s)", nrow(grid), workers))

  jobs <- seq_len(nrow(grid))
  args <- list(development = development, grid = grid, folds = folds, scales = scales,
               directory = normalizePath(directory, winslash = "/"))
  if (workers == 1L) {
    trials <- do.call(lapply, c(list(jobs, validate_candidate), args))
  } else {
    cluster <- parallel::makePSOCKcluster(workers, outfile = "")
    on.exit(parallel::stopCluster(cluster))
    invisible(parallel::clusterCall(cluster, function(path, libraries) {
      .libPaths(libraries)
      source(path, encoding = "UTF-8")
      NULL
    }, normalizePath(script, winslash = "/"), .libPaths()))
    trials <- do.call(parallel::parLapplyLB, c(list(cluster, jobs, validate_candidate), args))
  }
  do.call(rbind, trials)
}

rank_configs <- function(trials) {
  grid <- config_grid()
  summaries <- lapply(seq_len(nrow(grid)), function(i) {
    config <- grid[i, , drop = FALSE]
    scores <- trials$mape_pct[trials$config_id == config$config_id & trials$status == "ok"]
    complete <- length(scores) == length(fold_cutoffs) * length(experiment_seeds)
    cbind(config, data.frame(
      completed_fits = length(scores), eligible = complete,
      mean_mape_pct = if (complete) mean(scores) else NA_real_,
      sd_mape_pct = if (complete) sd(scores) else NA_real_,
      total_hidden_nodes = sum(hidden_nodes(config$architecture))
    ))
  })
  ranking <- do.call(rbind, summaries)
  ranked <- ranking[order(
    !ranking$eligible, round(ranking$mean_mape_pct, 6L),
    round(ranking$sd_mape_pct, 6L), ranking$epochs,
    ranking$total_hidden_nodes, ranking$config_id
  ), , drop = FALSE]
  ranked$rank <- NA_integer_
  ranked$rank[ranked$eligible] <- seq_len(sum(ranked$eligible))
  rownames(ranked) <- NULL
  ranked
}

prediction_rows <- function(data, method, model_id, predicted) {
  actual <- data$price[test_rows]
  data.frame(
    protocol = method, model_id = model_id, date = data$date[test_rows],
    actual_price = actual, predicted_price = predicted,
    ape_pct = ape_pct(actual, predicted)
  )
}

run_test <- function(data, selected) {
  message("Final test | fixed weights, expanding retraining and last-price benchmark")
  scale <- fit_price_scale(data, development_rows)
  configs <- rbind(book_configs[1:2, ], selected[names(book_configs)])
  ids <- c("model_1", "model_2", "selected_rnn")
  fixed <- lapply(seq_len(nrow(configs)), function(i) {
    fit <- fit_rnn(data, development_rows, scale, configs[i, , drop = FALSE], 2018L)
    forecast_one_step(fit, data, test_rows, scale)
  })
  rolling <- vapply(test_rows, function(month) {
    train <- seq_len(month - 1L)
    current_scale <- fit_price_scale(data, train)
    model <- fit_rnn(data, train, current_scale, book_configs[3L, ], 2018L)
    forecast_one_step(model, data, month, current_scale)
  }, numeric(1))
  naive <- exp(data$lag1[test_rows])
  combined <- Map(function(id, values) prediction_rows(data, "walk_forward", id, values),
                  c(ids, "monthly_refit", "naive_last_price"), c(fixed, list(rolling, naive)))
  do.call(rbind, combined)
}

reproduce_book <- function(data) {
  message("Book reproduction | full-series scaling and prediction inputs as printed")
  scale <- fit_price_scale(data, seq_len(nrow(data)))
  models <- lapply(1:2, function(i) {
    fit_rnn(data, development_rows, scale, book_configs[i, ], 2018L)
  })
  fitted <- lapply(models, predict_sequence, data = data, rows = development_rows, scale = scale)
  actual_scaled <- (data$log_price[development_rows] - scale$min) / scale$span
  fixed <- lapply(models, function(model) {
    unscale_price(predict_sequence(model, data, test_rows, scale), scale)
  })
  rolling <- vapply(test_rows, function(month) {
    model <- fit_rnn(data, seq_len(month - 1L), scale, book_configs[3L, ], 2018L)
    unscale_price(predict_sequence(model, data, month, scale), scale)
  }, numeric(1))
  predictions <- do.call(rbind, Map(
    function(id, values) prediction_rows(data, "book", id, values),
    book_configs$config_id, c(fixed, list(rolling))
  ))

  # Lewis (2017), Chapter 3, printed prediction and training-correlation tables.
  reference_actual <- c(112.10, 111.56, 111.55, 111.98, 111.84, 111.46)
  reference_predictions <- c(
    111.56, 109.38, 108.63, 108.32, 108.25, 108.21,
    106.54, 111.80, 110.95, 110.54, 110.35, 110.24,
    112.07, 112.14, 112.20, 112.25, 112.33, 112.40
  )
  reference_actual_repeated <- rep(reference_actual, length(book_configs$config_id))
  comparison <- transform(
    predictions, book_actual_price = reference_actual_repeated,
    book_predicted_price = reference_predictions,
    book_ape_pct = ape_pct(reference_actual_repeated, reference_predictions),
    actual_difference = actual_price - reference_actual_repeated,
    prediction_difference = predicted_price - reference_predictions
  )

  list(
    predictions = predictions, comparison = comparison,
    diagnostics = data.frame(
      model_id = book_configs$config_id[1:2],
      training_correlation = vapply(fitted, cor, numeric(1), y = actual_scaled),
      book_training_correlation = c(0.97937, 0.98555)
    ),
    fitted = data.frame(actual = actual_scaled, predicted = fitted[[1L]]),
    loss = do.call(rbind, lapply(1:2, function(i) {
      data.frame(model_id = book_configs$config_id[i], epoch = seq_len(book_configs$epochs[i]),
                 loss = as.numeric(models[[i]]$error))
    }))
  )
}

check_metrics <- function() {
  stopifnot(
    identical(ape_pct(100, 100), 0), identical(ape_pct(100, 90), 10),
    mean(ape_pct(c(100, 200), c(90, 220))) == 10,
    inherits(tryCatch(ape_pct(0, 1), error = identity), "error"),
    inherits(tryCatch(ape_pct(10, Inf), error = identity), "error"),
    inherits(tryCatch(ape_pct(1:2, 1), error = identity), "error")
  )
}

run_smoke <- function(development) {
  check_metrics()
  train <- 1:30
  validate <- 31:36
  scale <- fit_price_scale(development, train)
  stopifnot(
    identical(dim(input_array(development, train, scale)), c(1L, 30L, 4L)),
    isTRUE(all.equal(unscale_price((development$log_price[train] - scale$min) / scale$span, scale),
                     development$price[train], tolerance = 1e-12))
  )
  for (architecture in c("3", "3+2")) {
    for (activation in activations) {
      config <- rnn_config("smoke", architecture, 0.05, 2L, activation)
      model <- fit_rnn(development, train, scale, config, 2018L)
      repeated <- fit_rnn(development, train, scale, config, 2018L)
      predictions <- forecast_one_step(model, development, validate, scale)
      stopifnot(
        isTRUE(all.equal(predictions, forecast_one_step(repeated, development, validate, scale),
                         tolerance = 1e-12)),
        isTRUE(all.equal(predictions,
                         unscale_price(predict_sequence(model, development, 1:36, scale)[validate], scale),
                         tolerance = 1e-12))
      )
      message(sprintf("Smoke passed | hidden %s | %s | MAPE %.4f%%",
                      architecture, activation, mean(ape_pct(development$price[validate], predictions))))
    }
  }
  message("Smoke passed | metrics, lag and array checks, reproducibility and causal prediction prefixes")
}
