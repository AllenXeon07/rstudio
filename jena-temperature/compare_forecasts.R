# Compare already saved test models; no retraining.
Sys.setenv(JENA_MODE = "full", JENA_PACF = "none", JENA_VALIDATION_ONLY = "true",
           JENA_DEFINITIONS_ONLY = "true", JENA_OUTPUT = "jena-temperature/results-statistics")
source("jena-temperature/jena_temperature.R")
model_dir <- "jena-temperature/results-test-shortlist"
original <- read.csv(file.path(model_dir, "test_results.csv"))
ids <- c("gru32", "lstm64")
seeds <- c(2018L, 2019L, 2020L)
first_row <- val_end + 1L + cfg$lookback
target_rows <- seq.int(first_row + cfg$delay, nrow(data))
n <- length(target_rows)
pred <- data.frame(row = target_rows, timestamp = raw[target_rows, 1],
                   actual_c = values[target_rows, temperature_col],
                   persistence_c = values[target_rows - 144L, temperature_col])
for (id in ids) for (seed in seeds) {
  message(sprintf("Predicting %s / seed %d", id, seed))
  model <- load_model(file.path(model_dir, sprintf("%s_seed_%d.keras", id, seed)), compile = FALSE)
  gen <- new_test_gen()
  prediction <- unlist(lapply(seq_len(test_steps), function(i) {
    batch <- gen(); as.numeric(predict_on_batch(model, batch[[1]]))
  }), use.names = FALSE)
  stopifnot(length(prediction) == n)
  prediction <- prediction * sd_train[temperature_col] + mean_train[temperature_col]
  recorded <- original$test_mae[original$model_id == id & original$seed == seed] * sd_train[temperature_col]
  actual_mae <- mean(abs(prediction - pred$actual_c))
  stopifnot(length(recorded) == 1L, abs(actual_mae - recorded) < 1e-4)
  pred[[paste(id, seed, sep = "_")]] <- prediction
  message(sprintf("Verified MAE %.6f °C", actual_mae))
}
write.csv(pred, file.path(out, "aligned_predictions.csv"), row.names = FALSE)

# Mean of the three individual-model losses, NOT loss of an ensemble forecast.
gru_losses <- sapply(seeds, function(seed) abs(pred[[paste("gru32", seed, sep = "_")]] - pred$actual_c))
lstm_losses <- sapply(seeds, function(seed) abs(pred[[paste("lstm64", seed, sep = "_")]] - pred$actual_c))
persistence_loss <- abs(pred$persistence_c - pred$actual_c)
comparisons <- list(gru_vs_persistence = rowMeans(gru_losses) - persistence_loss,
                    gru_vs_lstm = rowMeans(gru_losses) - rowMeans(lstm_losses))

# Circular moving-block bootstrap: preserve within-block temporal dependence.
# Both models and all seeds share each resampled set of time indices.
bootstrap_ci <- function(d, block, repetitions = 2000L) {
  n <- length(d); count <- ceiling(n / block)
  extended <- c(d, d[seq_len(block - 1L)])
  cs <- c(0, cumsum(extended))
  sums <- cs[seq_len(n) + block] - cs[seq_len(n)]
  remainder <- n - (count - 1L) * block
  rem_sums <- cs[seq_len(n) + remainder] - cs[seq_len(n)]
  draws <- replicate(repetitions, {
    starts <- sample.int(n, count, replace = TRUE)
    (sum(sums[starts[-count]]) + rem_sums[starts[count]]) / n
  })
  c(mean_difference = mean(d), lower_95 = unname(quantile(draws, .025)),
    upper_95 = unname(quantile(draws, .975)))
}
set.seed(20261223)
intervals <- do.call(rbind, lapply(names(comparisons), function(name) do.call(rbind, lapply(c(1L, 7L, 14L), function(days) {
  ans <- bootstrap_ci(comparisons[[name]], 144L * days)
  data.frame(comparison = name, block_days = days, t(ans), repetitions = 2000L)
}))))
write.csv(intervals, file.path(out, "block_bootstrap.csv"), row.names = FALSE)
seed_results <- do.call(rbind, lapply(seq_along(seeds), function(i) data.frame(seed = seeds[i],
  gru_mae_c = mean(gru_losses[, i]), lstm_mae_c = mean(lstm_losses[, i]),
  persistence_mae_c = mean(persistence_loss),
  gru_minus_persistence_c = mean(gru_losses[, i] - persistence_loss),
  gru_minus_lstm_c = mean(gru_losses[, i] - lstm_losses[, i]))))
write.csv(seed_results, file.path(out, "seed_comparisons.csv"), row.names = FALSE)
main <- subset(intervals, block_days == 7L)
main$comparison <- factor(main$comparison, levels = c("gru_vs_lstm", "gru_vs_persistence"),
                          labels = c("GRU 32 − LSTM 64", "GRU 32 − persistence"))
p <- ggplot(main, aes(mean_difference, comparison)) + geom_vline(xintercept = 0, linetype = "dashed") +
  geom_errorbar(aes(xmin = lower_95, xmax = upper_95), orientation = "y", width = .12, colour = "#2878A6") +
  geom_point(size = 3, colour = "#123B55") +
  labs(title = "Perbedaan MAE pada test", subtitle = "Rata-rata loss 3 seed; interval bootstrap blok 7 hari (95%)",
       x = "Selisih MAE (°C); negatif berarti GRU lebih baik", y = NULL) + theme_bw(base_size = 12)
ggsave(file.path(out, "mae_difference_ci.png"), p, width = 10, height = 4.5, dpi = 150, bg = "white")
writeLines(capture.output(sessionInfo()), file.path(out, "session-info.txt"))
message("Completed statistical comparison: ", normalizePath(out))
