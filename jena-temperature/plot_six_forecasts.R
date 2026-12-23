# Plot all five shortlisted models and the persistence baseline together.
library(ggplot2)
p <- "jena-temperature/results-rolling"
data <- read.csv(file.path(p, "rolling_predictions.csv"), stringsAsFactors = FALSE)
labels <- c(gru32 = "GRU 32", lstm64 = "LSTM 64", gru64 = "GRU 64",
            cnn_gru32_gelu = "Conv1D + GRU 32 (GELU)", cnn_gru_book = "Conv1D + GRU (buku)")
data$time <- as.POSIXct(data$timestamp, format = "%d.%m.%Y %H:%M:%S", tz = "UTC")
stopifnot(!anyNA(data$time))
for (week in unique(data$period)) {
  sample <- data[data$period == week, ]
  frames <- lapply(names(labels), function(id) {
    rows <- sample[sample$model_id == id, ]
    data.frame(time = rows$time, panel = labels[[id]], actual = rows$actual_c, forecast = rows$mean_forecast_c)
  })
  baseline <- sample[sample$model_id == "gru32", ]
  frames[[length(frames) + 1L]] <- data.frame(time = baseline$time, panel = "Persistence", actual = baseline$actual_c, forecast = baseline$persistence_c)
  panels <- do.call(rbind, frames)
  panels$panel <- factor(panels$panel, levels = c(unname(labels), "Persistence"))
  long <- rbind(data.frame(time = panels$time, panel = panels$panel, series = "Aktual", value = panels$actual),
                data.frame(time = panels$time, panel = panels$panel, series = "Prediksi", value = panels$forecast))
  plot <- ggplot(long, aes(time, value, colour = series, linetype = series)) +
    geom_line(linewidth = .7) + facet_wrap(~panel, ncol = 2) +
    scale_colour_manual(values = c("Aktual" = "#222222", "Prediksi" = "#0072B2")) +
    scale_linetype_manual(values = c("Aktual" = "solid", "Prediksi" = "solid")) +
    scale_x_datetime(date_breaks = "2 days", date_labels = "%d %b") +
    labs(title = paste("Prediksi 24 jam: enam metode, minggu mulai", week),
         subtitle = "Model: rata-rata prediksi tiga seed; data tiap jam; bobot tetap",
         x = "Tanggal target (timestamp dataset)", y = "Suhu (°C)", colour = NULL, linetype = NULL) +
    theme_bw(base_size = 11) + theme(legend.position = "bottom", panel.grid.minor = element_blank())
  ggsave(file.path(p, paste0("six_methods_", week, ".png")), plot, width = 12, height = 9, dpi = 150, bg = "white")
}
