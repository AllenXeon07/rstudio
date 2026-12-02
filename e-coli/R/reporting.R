make_figures <- function(raw, pacf, lags, predictions, ranking, selected, loss, directory) {
  nodes <- hidden_nodes(as.character(selected$architecture))
  sizes <- c(length(lags), nodes, 1L)
  xpos <- seq(0.1, 0.9, length.out = length(sizes))
  ypos <- lapply(sizes, function(n) if (n == 1L) 0.5 else seq(0.15, 0.85, length.out = n))
  png(file.path(directory, "06_mlp_architecture.png"), 1200, 650, res = 130)
  par(mar = c(1, 1, 4, 1))
  plot.new(); plot.window(xlim = c(0, 1), ylim = c(0, 1))
  title(main = paste("Selected feed-forward MLP:", selected$architecture, "hidden nodes"))
  for (i in seq_len(length(sizes) - 1L)) {
    endpoints <- expand.grid(from = ypos[[i]], to = ypos[[i + 1L]])
    segments(xpos[i], endpoints$from, xpos[i + 1L], endpoints$to, col = "#CAD4DA")
  }
  for (i in seq_along(sizes)) {
    points(rep(xpos[i], sizes[i]), ypos[[i]], pch = 21, bg = if (i == 1L) "#257179" else if (i == length(sizes)) "#AD5624" else "#3653A1", col = "white", cex = 3)
    labels <- if (i == 1L) paste0("t-", lags) else if (i == length(sizes)) "y" else seq_len(sizes[i])
    text(xpos[i], ypos[[i]], labels = labels, col = "white", cex = 0.8)
    label <- if (i == 1L) "Input lags" else if (i == length(sizes)) "Predicted cases" else paste("Hidden layer", i - 1L, "(tanh)")
    text(xpos[i], 0.05, label, cex = 0.9)
  }
  dev.off()
  png(file.path(directory, "01_cases.png"), 1050, 520, res = 130)
  plot(raw$date, raw$cases, type = "l", col = "#155277", lwd = 2, xlab = "Week", ylab = "Reported cases", main = "Weekly reported E. coli infections")
  abline(v = raw$date[nrow(raw) - test_n], lty = 2, col = "#9B4A34"); dev.off()
  png(file.path(directory, "02_pacf.png"), 1050, 520, res = 130)
  plot(pacf$lag, pacf$pacf, type = "h", lwd = 2, col = "#155277", xlab = "Lag (weeks)", ylab = "PACF", main = "PACF on development data only")
  abline(h = c(-pacf$significance_limit[1], pacf$significance_limit[1]), lty = 2, col = "#9B4A34"); abline(h = 0, col = "grey50")
  points(lags, pacf$pacf[match(lags, pacf$lag)], pch = 19, col = "#C24B28"); dev.off()
  png(file.path(directory, "03_validation_mape.png"), 1050, 560, res = 130)
  eligible <- ranking[ranking$eligible, ]; ord <- order(eligible$mean_mape_pct, decreasing = TRUE)
  barplot(eligible$mean_mape_pct[ord], names.arg = eligible$config_id[ord], horiz = TRUE, las = 1,
          col = ifelse(eligible$config_id[ord] == selected$config_id, "#C24B28", "#155277"),
          xlab = "Mean validation MAPE (%)", main = "MLP architecture selection")
  dev.off()
  png(file.path(directory, "04_test_forecast.png"), 1050, 520, res = 130)
  ylim <- range(c(predictions$actual_cases, predictions$predicted_cases, predictions$naive_last_week))
  plot(predictions$date, predictions$actual_cases, type = "o", pch = 16, col = "#202124", ylim = ylim, xlab = "Week", ylab = "Cases", main = "One-week-ahead holdout forecasts")
  lines(predictions$date, predictions$predicted_cases, type = "o", pch = 17, col = "#C24B28")
  lines(predictions$date, predictions$naive_last_week, type = "o", pch = 15, col = "#155277")
  legend("topright", c("Actual", "Selected MLP", "Last-week baseline"), col = c("#202124", "#C24B28", "#155277"), lty = 1, pch = c(16,17,15), bty = "n"); dev.off()
  png(file.path(directory, "05_training_loss.png"), 1050, 520, res = 130)
  plot(seq_along(loss), loss, type = "l", col = "#6C2B72", lwd = 2, xlab = "Epoch", ylab = "MSE", main = "Training loss of selected MLP"); dev.off()
}

md_table <- function(x) c(paste0("| ", paste(names(x), collapse = " | "), " |"), paste0("| ", paste(rep("---", ncol(x)), collapse = " | "), " |"), apply(x, 1, function(r) paste0("| ", paste(r, collapse = " | "), " |")))
write_report <- function(raw, lags, development_raw_n, folds, ranking, selected, metrics, predictions, path) {
  selected_score <- metrics$mape_pct[metrics$model == "selected_mlp"]
  text <- c(
    "# Forecasting E. coli cases with a feed-forward MLP", "",
    sprintf("This project forecasts weekly `tscount::ecoli` cases. The selected MLP is **%s** (hidden layers: **%s**) with holdout MAPE **%.3f%%**.", selected$config_id, selected$architecture, selected_score), "",
    "## Data and reproducibility", "",
    "The data are `ecoli` from the `tscount` R package: weekly reported Escherichia coli infections in North Rhine-Westphalia, Germany, from January 2001 to May 2013. The project Docker image installs `tscount`; run these commands from the repository root:", "",
    "```powershell", "docker compose up -d --build", "docker compose exec -T -w /home/rstudio/project rstudio Rscript e-coli/run.R --smoke", "docker compose exec -T -w /home/rstudio/project rstudio Rscript e-coli/run.R --full", "```", "",
    "## PACF determines the inputs", "",
    sprintf("PACF is computed only from the first %d raw observations, preventing test leakage. Following the book's interpretation—that the first four partial autocorrelations are around or above 10%%—the model uses lags **%s**. The MLP therefore has **%d input nodes**.", development_raw_n, paste(lags, collapse = ", "), length(lags)), "",
    "![Weekly cases](results/01_cases.png)", "", "![PACF and selected inputs](results/02_pacf.png)", "",
    "## Hidden-layer experiment", "",
    "A feed-forward multilayer perceptron (not an RNN) is trained on min–max-scaled case counts with tanh hidden units and a linear output. It tests one, two, and three hidden layers: `4`, `8`, `10`, `12`, `10+2`, `12+6`, and `16+8+4`. `10+2` is the book's two-layer reference; `10` is its one-layer comparator. The notation `12+6`, for example, means 12 nodes in the first hidden layer and 6 in the second. To isolate the hidden-layer decision, every layout uses learning rate 0.03 and 300 epochs, and is evaluated over three expanding time-series folds and two seeds. Selection is based only on mean validation MAPE.", "",
    md_table(transform(ranking[ranking$eligible, c("config_id", "architecture", "learning_rate", "epochs", "hidden_layers", "total_nodes", "mean_mape_pct")], mean_mape_pct = sprintf("%.3f%%", mean_mape_pct))), "",
    "![Selected MLP architecture](results/06_mlp_architecture.png)", "",
    "The diagram shows the selected architecture from the original comparison. Each input is an observed lagged case count; the hidden nodes apply tanh, and the linear output is converted back to the case-count scale.", "",
    "![Validation comparison](results/03_validation_mape.png)", "",
    "## Final holdout evaluation", "",
    "The final 40 weeks remain untouched until the architecture is frozen. Forecasts are one week ahead: every test-row lag contains values available before that target week. The last-week baseline is included for context.", "",
    md_table(data.frame(Model = metrics$model, `MAPE (%)` = sprintf("%.3f", metrics$mape_pct), check.names = FALSE)), "",
    "![Holdout forecasts](results/04_test_forecast.png)", "", "![Training loss](results/05_training_loss.png)", "",
    "Detailed artifacts: [PACF](results/pacf.csv), [selected lags](results/selected_input_lags.csv), [validation trials](results/validation_trials.csv), [ranking](results/validation_ranking.csv), [selected configuration](results/selected_config.csv), [test predictions](results/test_predictions.csv), and [test MAPE](results/test_mape.csv)."
  )
  writeLines(text, path, useBytes = TRUE)
}
