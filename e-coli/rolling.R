source("e-coli/R/modeling.R", encoding = "UTF-8")
source("e-coli/R/reporting.R", encoding = "UTF-8")
raw <- load_ecoli()
d <- make_supervised(raw, 1:104)
# Five non-overlapping 26-week blocks, all before the original holdout.
development_n <- nrow(d$x) - test_n
cutoffs <- development_n - 26L * (5:1)
config <- data.frame(architecture = "8", epochs = 300L, learning_rate = 0.07, momentum = 0.9)
rows <- list()
for (f in seq_along(cutoffs)) {
  train <- seq_len(cutoffs[f]); test <- cutoffs[f] + 1:26
  predictions <- list(last_week = d$x[test, "lag_1"], seasonal_52 = d$x[test, "lag_52"])
  lag_sets <- list(mlp_lag1_4 = 1:4, mlp_lag52 = c(1:4, 52),
                   mlp_quarter = c(1:4, 13:17, 26),
                   mlp_semester = c(1:4, 26:30, 52),
                   mlp_seasonal = c(1:4, 52:56, 104), mlp_full52 = 1:52)
  for (name in names(lag_sets)) {
    cols <- paste0("lag_", lag_sets[[name]])
    x <- d$x[, cols, drop = FALSE]
    scaler <- fit_scaler(x, d$y, train, "standard")
    scaled <- scale_xy(x, d$y, scaler)
    model <- fit_mlp(scaled$x[train, , drop = FALSE], scaled$y[train], config, 2026L)
    predictions[[name]] <- pmax(0, unscale_y(predict_mlp(model, scaled$x[test, , drop = FALSE]), scaler))
  }
  features <- data.frame(cases = d$cases, lag1 = d$x[, "lag_1"], lag52 = d$x[, "lag_52"])
  count_model <- glm(cases ~ log1p(lag1) + log1p(lag52), data = features[train, ], family = poisson())
  predictions$poisson <- as.numeric(predict(count_model, newdata = features[test, ], type = "response"))
  threshold <- unname(quantile(d$cases[train], 0.95))
  rows[[f]] <- do.call(rbind, lapply(names(predictions), function(name) data.frame(
    fold = f, year = d$year[test], week = d$week[test], model = name,
    actual = d$cases[test], predicted = predictions[[name]], spike_threshold = threshold,
    spike = d$cases[test] > threshold)))
}
p <- do.call(rbind, rows)
stopifnot(all(is.finite(p$predicted)), all(p$predicted >= 0), !anyDuplicated(p[c("fold", "year", "week", "model")]))
metrics <- do.call(rbind, lapply(split(p, p$model), function(z) data.frame(
  model = z$model[1], n = nrow(z), mae = mean(abs(z$actual - z$predicted)),
  rmse = sqrt(mean((z$actual - z$predicted)^2)), mape_pct = mape(z$actual, z$predicted),
  spike_n = sum(z$spike), spike_mae = if (any(z$spike)) mean(abs(z$actual[z$spike] - z$predicted[z$spike])) else NA_real_)))
metrics <- metrics[order(metrics$mae), ]
fold_metrics <- do.call(rbind, lapply(split(p, list(p$fold, p$model), drop = TRUE), function(z) data.frame(
  fold = z$fold[1], model = z$model[1], mae = mean(abs(z$actual - z$predicted)),
  rmse = sqrt(mean((z$actual - z$predicted)^2)), mape_pct = mape(z$actual, z$predicted))))
write.csv(p, "e-coli/results/rolling_predictions.csv", row.names = FALSE)
write.csv(metrics, "e-coli/results/rolling_metrics.csv", row.names = FALSE)
write.csv(fold_metrics, "e-coli/results/rolling_fold_metrics.csv", row.names = FALSE)
spikes <- p[p$spike, ]; write.csv(spikes, "e-coli/results/rolling_spikes.csv", row.names = FALSE)
tab <- metrics; tab[, c("mae", "rmse", "mape_pct", "spike_mae")] <- lapply(tab[, c("mae", "rmse", "mape_pct", "spike_mae")], function(x) sprintf("%.2f", x))
report <- c("## Rolling evaluation and seasonal inputs", "",
  "Five non-overlapping 26-week blocks precede the original 40-week holdout. Each model is fitted once at the beginning of each block; forecasts are one week ahead using observed lags as they become available. Lag 52 means 52 observations earlier, not necessarily the same epidemiological week. All methods share the same 130 targets.", "",
  "All MLPs use eight tanh units, standard scaling fitted on each training period, learning rate 0.07, momentum 0.9, 300 epochs and the same seed. Input sets are lags 1-4; lags 1-4 plus 52; quarterly lags 1-4, 13-17 and 26; half-year lags 1-4, 26-30 and 52; annual lags 1-4, 52-56 and 104; and all 52 lags from 1 through 52. Periods of 13, 26 and 52 observations are approximations to calendar quarters, half-years and years. To make the comparison fair, every model uses the same training targets beginning after lag 104 and the same test targets. This reduces training history for the smaller models. The seasonal lags are predictors, not seasonal differencing as in SARIMA. The Poisson regression uses log1p of lags 1 and 52; last-week and 52-week seasonal naive forecasts provide benchmarks.", "",
  "These blocks overlap previous validation periods and the MLP settings were selected using earlier results. Thus this is an exploratory historical comparison, not a fresh independent test. MAE and RMSE are in cases. MAPE divides by max(actual, 1), so zero counts use denominator 1.", "",
  md_table(tab), "", sprintf("The lowest overall MAE is %.2f cases (%s); the lowest MAPE is %.2f%% (%s). These are exploratory comparisons with a single initialization per fold, so differences can reflect initialization as well as the input structure. Five blocks are too few to establish a universal winner.", min(metrics$mae), metrics$model[which.min(metrics$mae)], min(metrics$mape_pct), metrics$model[which.min(metrics$mape_pct)]), "",
  "A spike is an actual count above the 95th percentile of the corresponding fold's training counts. Spike MAE measures the error only on those weeks; this is a descriptive threshold, not a real-time outbreak alarm. The third block contains the 2011 surge: on week 21, cases rose from 6 to 43, so even the last-week baseline missed the initial jump. It adapted as subsequent counts became available. The models use observed recent counts and cannot anticipate an abrupt shift without advance information.", "",
  "[Predictions](results/rolling_predictions.csv) | [Metrics by fold](results/rolling_fold_metrics.csv) | [Spike observations](results/rolling_spikes.csv)")
base <- readLines("e-coli/report.md", encoding = "UTF-8", warn = FALSE)
marker <- "## Rolling evaluation and seasonal inputs"
if (any(base == marker)) base <- head(base, which(base == marker)[1] - 1L)
writeLines(enc2utf8(c(base, "", report)), "e-coli/report.md", useBytes = TRUE)
