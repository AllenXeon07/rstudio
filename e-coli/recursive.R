source("e-coli/R/modeling.R", encoding = "UTF-8")
raw <- load_ecoli()
d <- make_supervised(raw, input_lags)
n_train <- nrow(d$x) - test_n
train <- seq_len(n_train)
selected <- read.csv("e-coli/results/selected_config.csv", stringsAsFactors = FALSE)[1, ]
selected$architecture <- as.character(selected$architecture)
scaler <- fit_scaler(d$x, d$y, train)
scaled <- scale_xy(d$x, d$y, scaler)
model <- fit_mlp(scaled$x[train, , drop = FALSE], scaled$y[train], selected, 2026L)
origin <- nrow(raw) - test_n
history <- raw$cases[seq_len(origin)]
predictions <- numeric(test_n)
for (h in seq_len(test_n)) {
  inputs <- matrix(history[length(history) + 1L - input_lags], nrow = 1L)
  colnames(inputs) <- colnames(d$x)
  x <- scale_xy(inputs, 0, scaler)$x
  predictions[h] <- max(0, unscale_y(predict_mlp(model, x), scaler))
  history <- c(history, predictions[h])
}
actual <- raw$cases[(origin + 1L):nrow(raw)]
one_step <- read.csv("e-coli/results/test_predictions.csv")
stopifnot(identical(as.numeric(actual), as.numeric(one_step$actual_cases)),
          isTRUE(all.equal(predictions[1], one_step$predicted_cases[1], tolerance = 1e-10)))
out <- data.frame(horizon = seq_len(test_n), year = raw$year[(origin + 1L):nrow(raw)],
                  week = raw$week[(origin + 1L):nrow(raw)], actual = actual,
                  recursive_mlp = predictions, one_step_mlp = one_step$predicted_cases,
                  fixed_origin_naive = rep(tail(raw$cases[seq_len(origin)], 1L), test_n))
write.csv(out, "e-coli/results/recursive_predictions.csv", row.names = FALSE)
metrics <- do.call(rbind, lapply(c("recursive_mlp", "one_step_mlp", "fixed_origin_naive"), function(name) data.frame(
  model = name, mae = mean(abs(actual - out[[name]])), rmse = sqrt(mean((actual - out[[name]])^2)),
  mape_pct = mape(actual, out[[name]]))))
write.csv(metrics, "e-coli/results/recursive_metrics.csv", row.names = FALSE)
png("e-coli/results/recursive_forecast.png", width = 1050, height = 520, res = 130)
matplot(out$horizon, cbind(actual, predictions, out$one_step_mlp, out$fixed_origin_naive), type = "l",
        lty = c(1, 1, 2, 3), lwd = 2, col = c("black", "#C24B28", "#155277", "#777777"),
        xlab = "Weeks after forecast origin", ylab = "Cases", main = "Fixed-origin and one-step forecasts")
legend("topright", c("Actual", "Recursive MLP", "One-step MLP", "Fixed-origin naive"),
       col = c("black", "#C24B28", "#155277", "#777777"), lty = c(1, 1, 2, 3), lwd = 2, bty = "n")
dev.off()
source("e-coli/R/reporting.R", encoding = "UTF-8")
tab <- metrics
tab[, c("mae", "rmse", "mape_pct")] <- lapply(tab[, c("mae", "rmse", "mape_pct")], function(x) sprintf("%.2f", x))
section <- c("## Fixed-origin multi-week forecast", "",
  "The selected original MLP forecasts all 40 test weeks from the last development week. Each prediction is fed back as an input for later horizons; no actual test counts are used as inputs. The one-step comparison uses the same fitted model but receives actual earlier test counts. The fixed-origin naive forecast repeats the final observed development count. The first MLP prediction is identical under both protocols.", "",
  md_table(tab), "", "![Recursive and one-step forecasts](results/recursive_forecast.png)", "",
  "This is a retrospective comparison on the previously inspected test period, not a new independent evaluation. Predictions are continuous and clipped to zero when negative. [Weekly predictions](results/recursive_predictions.csv) | [Metrics](results/recursive_metrics.csv)")
report <- readLines("e-coli/report.md", encoding = "UTF-8", warn = FALSE)
marker <- "## Fixed-origin multi-week forecast"
if (any(report == marker)) report <- head(report, which(report == marker)[1] - 1L)
writeLines(enc2utf8(c(report, "", section)), "e-coli/report.md", useBytes = TRUE)
