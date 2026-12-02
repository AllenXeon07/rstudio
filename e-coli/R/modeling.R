# Feed-forward MLP forecasting for tscount::ecoli.  No recurrent state is used.
set.seed(2026)
max_pacf_lag <- 52L              # Inspect up to one epidemiological year.
input_lags <- 1:4                # The book's PACF-guided initial specification.
test_n <- 40L                    # Its final 40 weekly observations are the test set.
validation_horizon <- 13L        # One calendar quarter of weekly forecasts.
experiment_seeds <- c(2024L, 2025L)

load_ecoli <- function() {
  data("ecoli", package = "tscount", envir = environment())
  raw <- get("ecoli", envir = environment())
  needed <- c("year", "week", "cases")
  if (!is.data.frame(raw) || !all(needed %in% names(raw))) {
    stop("tscount::ecoli must be a data frame with year, week, and cases.")
  }
  raw <- raw[needed]
  raw$date <- as.Date(sprintf("%04d-01-04", raw$year)) + 7L * (raw$week - 1L)
  if (any(!is.finite(raw$cases)) || any(raw$cases < 0) || anyDuplicated(raw[c("year", "week")])) {
    stop("E. coli cases must be unique, finite, non-negative weekly counts.")
  }
  raw
}

compute_pacf <- function(cases) {
  p <- stats::pacf(cases, lag.max = max_pacf_lag, plot = FALSE)
  data.frame(lag = as.integer(p$lag), pacf = as.numeric(p$acf),
             significance_limit = 1.96 / sqrt(length(cases)))
}

select_input_lags <- function(pacf_table) {
  # Lewis's PACF discussion identifies the first four partial autocorrelations
  # (roughly 0.10 or higher) as a sensible initial input window.  Preserve that
  # interpretable choice while saving the PACF table and figure for inspection.
  stopifnot(all(input_lags %in% pacf_table$lag))
  input_lags
}

make_supervised <- function(raw, lags) {
  first <- max(lags) + 1L
  target_row <- first:nrow(raw)
  x <- sapply(lags, function(k) raw$cases[target_row - k])
  if (is.null(dim(x))) x <- matrix(x, ncol = 1L)
  colnames(x) <- paste0("lag_", lags)
  list(
    x = x, y = raw$cases[target_row],
    cases = raw$cases[target_row], previous_cases = raw$cases[target_row - 1L], date = raw$date[target_row],
    year = raw$year[target_row], week = raw$week[target_row]
  )
}

fit_scaler <- function(x, y, rows, method = "minmax") {
  if (method == "standard") {
    center <- colMeans(x[rows, , drop = FALSE]); spread <- apply(x[rows, , drop = FALSE], 2L, sd)
    spread[!is.finite(spread) | spread == 0] <- 1
    ys <- sd(y[rows]); if (!is.finite(ys) || ys == 0) ys <- 1
    return(list(x_min = center, x_span = spread, y_min = mean(y[rows]), y_span = ys))
  }
  mins <- apply(x[rows, , drop = FALSE], 2L, min)
  spans <- apply(x[rows, , drop = FALSE], 2L, function(z) diff(range(z)))
  spans[spans == 0] <- 1
  y_min <- min(y[rows]); y_span <- diff(range(y[rows])); if (y_span == 0) y_span <- 1
  list(x_min = mins, x_span = spans, y_min = y_min, y_span = y_span)
}
scale_xy <- function(x, y, scaler) {
  list(x = sweep(sweep(x, 2L, scaler$x_min, "-"), 2L, scaler$x_span, "/"),
       y = (y - scaler$y_min) / scaler$y_span)
}
unscale_y <- function(y, scaler) y * scaler$y_span + scaler$y_min

mlp_config <- function(config_id, architecture, learning_rate, epochs) {
  data.frame(config_id, architecture, learning_rate, epochs, stringsAsFactors = FALSE)
}
hidden_nodes <- function(architecture) as.integer(strsplit(architecture, "+", fixed = TRUE)[[1L]])
config_grid <- function() {
  # Hold optimisation settings fixed so the experiment isolates hidden-layer depth
  # and width, the modelling decision under discussion.
  grid <- expand.grid(architecture = c("4", "8", "10", "12", "10+2", "12+6", "16+8+4"),
                      learning_rate = 0.03, epochs = 300L,
                      KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  cbind(config_id = sprintf("M%02d", seq_len(nrow(grid))), grid)
}

# A small, transparent MLP implementation: tanh hidden layers and a linear output.
# It supports one or more hidden layers, which nnet::nnet does not.
fit_mlp <- function(x, y, config, seed) {
  set.seed(seed)
  widths <- c(ncol(x), hidden_nodes(config$architecture), 1L)
  weights <- lapply(seq_len(length(widths) - 1L), function(i) {
    matrix(stats::runif((widths[i] + 1L) * widths[i + 1L], -0.25, 0.25),
           nrow = widths[i] + 1L, ncol = widths[i + 1L])
  })
  losses <- numeric(config$epochs)
  velocity <- lapply(weights, function(w) w * 0)
  momentum <- if ("momentum" %in% names(config)) config$momentum else 0
  for (epoch in seq_len(config$epochs)) {
    activations <- vector("list", length(widths)); activations[[1L]] <- x
    for (i in seq_along(weights)) {
      z <- cbind(activations[[i]], 1) %*% weights[[i]]
      activations[[i + 1L]] <- if (i == length(weights)) z else tanh(z)
    }
    prediction <- activations[[length(activations)]]
    losses[epoch] <- mean((prediction - y)^2)
    delta <- 2 * (prediction - y) / nrow(x)
    gradients <- vector("list", length(weights))
    for (i in rev(seq_along(weights))) {
      gradients[[i]] <- crossprod(cbind(activations[[i]], 1), delta)
      if (i > 1L) {
        delta <- (delta %*% t(weights[[i]][-nrow(weights[[i]]), , drop = FALSE])) *
          (1 - activations[[i]]^2)
      }
    }
    for (i in seq_along(weights)) {
      velocity[[i]] <- momentum * velocity[[i]] - config$learning_rate * gradients[[i]]
      weights[[i]] <- weights[[i]] + velocity[[i]]
    }
  }
  if (any(!is.finite(losses))) stop("MLP training produced a non-finite loss.")
  list(weights = weights, loss = losses)
}

predict_mlp <- function(model, x) {
  a <- x
  for (i in seq_along(model$weights)) {
    a <- cbind(a, 1) %*% model$weights[[i]]
    if (i != length(model$weights)) a <- tanh(a)
  }
  as.numeric(a)
}
mape <- function(actual, predicted) mean(100 * abs(actual - predicted) / pmax(actual, 1))

validation_folds <- function(n_development) {
  cutoffs <- n_development - validation_horizon * rev(1:3)
  if (min(cutoffs) < 30L) stop("Not enough development observations for three validation folds.")
  data.frame(fold = seq_along(cutoffs), cutoff = cutoffs,
             validation_start = cutoffs + 1L, validation_end = cutoffs + validation_horizon)
}

validate_config <- function(config, supervised, development_n, folds) {
  rows <- list(); i <- 0L
  for (f in seq_len(nrow(folds))) for (seed in experiment_seeds) {
    train <- seq_len(folds$cutoff[f]); valid <- (folds$cutoff[f] + 1L):folds$validation_end[f]
    result <- tryCatch({
      method <- if ("normalization" %in% names(config)) config$normalization else "minmax"
      scaler <- fit_scaler(supervised$x, supervised$y, train, method); scaled <- scale_xy(supervised$x, supervised$y, scaler)
      model <- fit_mlp(scaled$x[train, , drop = FALSE], scaled$y[train], config, seed)
      predicted <- pmax(0, unscale_y(predict_mlp(model, scaled$x[valid, , drop = FALSE]), scaler))
      score <- mape(supervised$cases[valid], predicted)
      if (!is.finite(score)) stop("Non-finite validation score")
      score
    }, error = identity)
    i <- i + 1L
    rows[[i]] <- data.frame(config, fold = folds$fold[f], seed = seed,
                            mape_pct = if (inherits(result, "error")) NA_real_ else result,
                            status = if (inherits(result, "error")) "failed" else "ok",
                            detail = if (inherits(result, "error")) conditionMessage(result) else "")
  }
  do.call(rbind, rows)
}

rank_configs <- function(trials) {
  grid <- config_grid()
  expected_fits <- length(unique(trials$fold)) * length(experiment_seeds)
  out <- do.call(rbind, lapply(seq_len(nrow(grid)), function(i) {
    config <- grid[i, ]; score <- trials$mape_pct[trials$config_id == config$config_id & trials$status == "ok"]
    cbind(config, completed_fits = length(score), eligible = length(score) == expected_fits,
          mean_mape_pct = if (length(score) == expected_fits) mean(score) else NA_real_,
          sd_mape_pct = if (length(score) == expected_fits) stats::sd(score) else NA_real_,
          hidden_layers = length(hidden_nodes(config$architecture)), total_nodes = sum(hidden_nodes(config$architecture)))
  }))
  out <- out[order(!out$eligible, out$mean_mape_pct, out$sd_mape_pct, out$total_nodes), ]; out$rank <- NA_integer_
  out$rank[out$eligible] <- seq_len(sum(out$eligible)); rownames(out) <- NULL; out
}

run_full <- function(raw, project) {
  # PACF is based on the 600-week training period.  Lagging then leaves exactly
  # 600 development examples and the book's 40-week final holdout.
  development_raw_n <- nrow(raw) - test_n
  pacf_table <- compute_pacf(raw$cases[seq_len(development_raw_n)])
  lags <- select_input_lags(pacf_table)
  supervised <- make_supervised(raw, lags)
  development_n <- nrow(supervised$x) - test_n
  test <- (development_n + 1L):nrow(supervised$x)
  folds <- validation_folds(development_n)
  trials <- do.call(rbind, lapply(seq_len(nrow(config_grid())), function(i)
    validate_config(config_grid()[i, , drop = FALSE], supervised, development_n, folds)))
  ranking <- rank_configs(trials)
  if (!any(ranking$eligible)) stop("No MLP architecture completed all validation fits.")
  selected <- ranking[which(ranking$eligible)[1L], , drop = FALSE]
  train <- seq_len(development_n); scaler <- fit_scaler(supervised$x, supervised$y, train)
  scaled <- scale_xy(supervised$x, supervised$y, scaler)
  model <- fit_mlp(scaled$x[train, , drop = FALSE], scaled$y[train], selected, 2026L)
  prediction <- pmax(0, unscale_y(predict_mlp(model, scaled$x[test, , drop = FALSE]), scaler))
  results <- file.path(project, "results"); dir.create(results, recursive = TRUE, showWarnings = FALSE)
  write.csv(pacf_table, file.path(results, "pacf.csv"), row.names = FALSE)
  write.csv(data.frame(lag = lags), file.path(results, "selected_input_lags.csv"), row.names = FALSE)
  write.csv(folds, file.path(results, "validation_folds.csv"), row.names = FALSE)
  write.csv(trials, file.path(results, "validation_trials.csv"), row.names = FALSE)
  write.csv(ranking, file.path(results, "validation_ranking.csv"), row.names = FALSE)
  write.csv(selected, file.path(results, "selected_config.csv"), row.names = FALSE)
  predictions <- data.frame(year = supervised$year[test], week = supervised$week[test], date = supervised$date[test],
                            actual_cases = supervised$cases[test], predicted_cases = prediction,
                            naive_last_week = supervised$previous_cases[test],
                            ape_pct = 100 * abs(supervised$cases[test] - prediction) / pmax(supervised$cases[test], 1))
  write.csv(predictions, file.path(results, "test_predictions.csv"), row.names = FALSE)
  metrics <- data.frame(model = c("selected_mlp", "naive_last_week"),
                        mape_pct = c(mape(predictions$actual_cases, predictions$predicted_cases),
                                     mape(predictions$actual_cases, predictions$naive_last_week)))
  write.csv(metrics, file.path(results, "test_mape.csv"), row.names = FALSE)
  write.csv(data.frame(epoch = seq_along(model$loss), loss = model$loss), file.path(results, "training_loss.csv"), row.names = FALSE)
  make_figures(raw, pacf_table, lags, predictions, ranking, selected, model$loss, results)
  write_report(raw, lags, development_raw_n, folds, ranking, selected, metrics, predictions, file.path(project, "report.md"))
  message("Full run finished | e-coli/results/ and e-coli/report.md published")
}

run_smoke <- function(raw) {
  pacf <- compute_pacf(raw$cases[1:100]); lags <- select_input_lags(pacf); data <- make_supervised(raw, lags)
  scaler <- fit_scaler(data$x, data$y, 1:60); scaled <- scale_xy(data$x, data$y, scaler)
  config <- mlp_config("smoke", "4+2", 0.01, 5L)
  a <- fit_mlp(scaled$x[1:60, , drop = FALSE], scaled$y[1:60], config, 1L)
  b <- fit_mlp(scaled$x[1:60, , drop = FALSE], scaled$y[1:60], config, 1L)
  stopifnot(length(lags) >= 1L, length(a$loss) == 5L,
            isTRUE(all.equal(predict_mlp(a, scaled$x[61:65, , drop = FALSE]), predict_mlp(b, scaled$x[61:65, , drop = FALSE]))))
  message("Smoke passed | PACF lag selection, scaling, multi-layer MLP, and reproducibility")
}
