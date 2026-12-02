# Compare optimizer and normalization settings on development folds only.
source("e-coli/R/modeling.R", encoding = "UTF-8")
source("e-coli/R/reporting.R", encoding = "UTF-8")
raw <- load_ecoli()
supervised <- make_supervised(raw, input_lags)
development_n <- nrow(supervised$x) - test_n
folds <- validation_folds(development_n)
grid <- expand.grid(learning_rate = c(0.001, 0.01, 0.03, 0.07),
                    momentum = c(0, 0.5, 0.9), normalization = c("minmax", "standard"),
                    stringsAsFactors = FALSE)
grid <- cbind(config_id = sprintf("H%02d", seq_len(nrow(grid))), architecture = "8",
              epochs = 300L, grid)
trials <- do.call(rbind, lapply(seq_len(nrow(grid)), function(i) {
  message("Validation ", i, "/", nrow(grid))
  validate_config(grid[i, , drop = FALSE], supervised, development_n, folds)
}))
ranking <- do.call(rbind, lapply(seq_len(nrow(grid)), function(i) {
  rows <- trials[trials$config_id == grid$config_id[i], ]
  ok <- all(rows$status == "ok") && all(is.finite(rows$mape_pct))
  cbind(grid[i, ], completed_fits = sum(rows$status == "ok"), eligible = ok,
        mean_mape_pct = if (ok) mean(rows$mape_pct) else NA_real_,
        sd_mape_pct = if (ok) sd(rows$mape_pct) else NA_real_)
}))
ranking <- ranking[order(!ranking$eligible, ranking$mean_mape_pct), ]
dir.create("e-coli/results", showWarnings = FALSE)
write.csv(trials, "e-coli/results/optimizer_trials.csv", row.names = FALSE)
write.csv(ranking, "e-coli/results/optimizer_ranking.csv", row.names = FALSE)
if (!any(ranking$eligible)) stop("No configuration completed all validation fits")
best <- ranking[which(ranking$eligible)[1], ]
table <- ranking
table$mean_mape_pct <- sprintf("%.3f", table$mean_mape_pct)
table$sd_mape_pct <- sprintf("%.3f", table$sd_mape_pct)
report <- c("## Learning rate, momentum, and normalization", "",
  "The 8-node architecture is fixed to compare four learning rates (0.001, 0.01, 0.03, 0.07), three momentum values (0, 0.5, 0.9), and min-max versus z-score normalization. Each combination uses 300 full-batch epochs, three expanding 13-week validation folds, and two seeds. Scalers are fitted separately on each fold's training data, for both inputs and target.", "",
  sprintf("The lowest mean validation MAPE is %.3f%% for learning rate %.3f, momentum %.1f, and %s normalization. Standard deviation across the six fits is %.3f percentage points.", best$mean_mape_pct, best$learning_rate, best$momentum, best$normalization, best$sd_mape_pct), "",
  "Momentum carries a fraction of the previous weight update forward; its effect depends on the learning rate and normalization. Min-max maps training values to a unit range; z-score centers them and divides by the training standard deviation. Validation values can fall outside the training range.", "",
  "The final test period was already inspected in the earlier architecture experiment, so it is not an untouched test for this follow-up selection. These results describe validation performance, not an independent estimate of generalization.", "",
  md_table(table), "", "[Individual fits](results/optimizer_trials.csv) | [Ranking](results/optimizer_ranking.csv)")
architecture_report <- readLines("e-coli/report.md", encoding = "UTF-8", warn = FALSE)
architecture_report <- sub("## Final holdout evaluation", "## Original architecture experiment: holdout evaluation", architecture_report, fixed = TRUE)
architecture_report <- sub("The final 40 weeks remain untouched until the architecture is frozen.", "The final 40 weeks were held out until the architecture was frozen for this original experiment.", architecture_report, fixed = TRUE)
marker <- "## Learning rate, momentum, and normalization"
if (any(architecture_report == marker)) architecture_report <- head(architecture_report, which(architecture_report == marker)[1] - 1L)
writeLines(enc2utf8(c(architecture_report, "", report)), "e-coli/report.md", useBytes = TRUE)
