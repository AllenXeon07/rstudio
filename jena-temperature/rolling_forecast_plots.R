# Actual-versus-forecast lines for five saved models and four prespecified test weeks.
# The model weights remain fixed; observed weather is updated at each forecast origin.
Sys.setenv(JENA_MODE = "full", JENA_PACF = "none", JENA_VALIDATION_ONLY = "true",
           JENA_DEFINITIONS_ONLY = "true", JENA_OUTPUT = "jena-temperature/results-rolling")
source("jena-temperature/jena_temperature.R")
previous <- read.csv("jena-temperature/results-statistics/aligned_predictions.csv")
previous$time <- as.POSIXct(previous$timestamp, format = "%d.%m.%Y %H:%M:%S", tz = "UTC")
stopifnot(!anyNA(previous$time))
starts <- as.POSIXct(c("2015-01-15", "2015-07-15", "2016-01-15", "2016-07-15"), tz = "UTC")
is_example <- rep(FALSE, nrow(previous))
period <- rep(NA_character_, nrow(previous))
for (start in as.numeric(starts)) {
  start <- as.POSIXct(start, origin = "1970-01-01", tz = "UTC")
  take <- previous$time >= start & previous$time < start + 7 * 86400 & format(previous$time, "%M:%S", tz = "UTC") == "00:00"
  is_example <- is_example | take
  period[take] <- format(start, "%Y-%m-%d", tz = "UTC")
}
sampled <- previous[is_example, , drop = FALSE]
sampled$period <- period[is_example]
stopifnot(nrow(sampled) == 4L * 7L * 24L)
model_dir <- "jena-temperature/results-test-shortlist"
model_ids <- c("gru32", "lstm64", "gru64", "cnn_gru32_gelu", "cnn_gru_book")
labels <- c(gru32 = "GRU 32", lstm64 = "LSTM 64", gru64 = "GRU 64",
            cnn_gru32_gelu = "Conv1D + GRU 32 (GELU)", cnn_gru_book = "Conv1D + GRU (buku)")
seeds <- c(2018L, 2019L, 2020L)
all_rows <- list()
for (id in model_ids) {
  forecasts <- matrix(NA_real_, nrow(sampled), length(seeds))
  for (k in seq_along(seeds)) {
    seed <- seeds[k]; column <- paste(id, seed, sep = "_")
    if (column %in% names(sampled)) {
      forecasts[, k] <- sampled[[column]]
    } else {
      message(sprintf("Predicting selected weeks: %s / seed %d", id, seed))
      model <- load_model(file.path(model_dir, sprintf("%s_seed_%d.keras", id, seed)), compile = FALSE)
      indices <- split(seq_len(nrow(sampled)), ceiling(seq_len(nrow(sampled)) / cfg$batch_size))
      for (ix in indices) {
        rows <- sampled$row[ix] - cfg$delay
        samples <- array(0, dim = c(length(ix), cfg$lookback %/% cfg$step, n_features))
        for (j in seq_along(rows)) samples[j, , ] <- data[seq(rows[j] - cfg$lookback, rows[j] - 1L, by = cfg$step), , drop = FALSE]
        forecasts[ix, k] <- as.numeric(predict_on_batch(model, samples)) * sd_train[temperature_col] + mean_train[temperature_col]
      }
    }
  }
  result <- data.frame(model_id = id, timestamp = sampled$timestamp, period = sampled$period,
                       actual_c = sampled$actual_c, persistence_c = sampled$persistence_c,
                       seed_2018_c = forecasts[, 1], seed_2019_c = forecasts[, 2], seed_2020_c = forecasts[, 3],
                       mean_forecast_c = rowMeans(forecasts))
  all_rows[[id]] <- result
  plotted <- rbind(data.frame(time = sampled$time, period = sampled$period, kind = "Aktual", value = sampled$actual_c),
                   data.frame(time = sampled$time, period = sampled$period, kind = "Prediksi rata-rata 3 seed", value = result$mean_forecast_c),
                   data.frame(time = sampled$time, period = sampled$period, kind = "Persistence", value = sampled$persistence_c))
  plotted$kind <- factor(plotted$kind, levels = c("Aktual", "Prediksi rata-rata 3 seed", "Persistence"))
  p <- ggplot(plotted, aes(time, value, colour = kind, linetype = kind)) + geom_line(linewidth = .65) +
    facet_wrap(~period, ncol = 1, scales = "free_x") +
    scale_colour_manual(values = c("Aktual" = "#222222", "Prediksi rata-rata 3 seed" = "#0072B2", "Persistence" = "#D55E00")) +
    scale_linetype_manual(values = c("Aktual" = "solid", "Prediksi rata-rata 3 seed" = "solid", "Persistence" = "dashed")) +
    scale_x_datetime(date_breaks = "1 day", date_labels = "%d %b") +
    labs(title = paste("Suhu aktual dan prediksi 24 jam:", labels[[id]]),
         subtitle = "Empat minggu yang ditentukan sebelumnya; prediksi setiap jam, bobot model tetap",
         x = "Tanggal target (timestamp dataset)", y = "Suhu (°C)", colour = NULL, linetype = NULL) +
    theme_bw(base_size = 11) + theme(legend.position = "bottom", panel.grid.minor = element_blank())
  ggsave(file.path(out, paste0("rolling_", id, ".png")), p, width = 12, height = 10, dpi = 150, bg = "white")
}
write.csv(do.call(rbind, all_rows), file.path(out, "rolling_predictions.csv"), row.names = FALSE)
message("Completed rolling-origin visualizations in ", normalizePath(out))
