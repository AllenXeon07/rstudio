# Rebuild report figures from the completed, fixed-window experiment.
library(ggplot2)
p <- "jena-temperature/results-tonight"
validation <- read.csv(file.path(p, "validation_results.csv"))
history <- read.csv(file.path(p, "training_history.csv"))
tests <- read.csv(file.path(p, "test_results.csv"))
baseline <- read.csv(file.path(p, "baseline.csv"))
scale <- read.csv(file.path(p, "temperature_scaling.csv"))$temperature_sd
labels <- c(cnn_book = "Conv1D buku", cnn_gru_book = "Conv1D + GRU buku", gru_book = "GRU teregulasi", lstm64 = "LSTM 64")
validation$model <- factor(labels[validation$model_id], levels = rev(unname(labels)))
validation$mae_c <- validation$best_val_mae * scale
means <- aggregate(mae_c ~ model, validation, mean)
vbase <- subset(baseline, split == "validation" & baseline == "persistence")$mae * scale
plot1 <- ggplot(validation, aes(mae_c, model)) +
  geom_vline(xintercept = vbase, linetype = "dashed", colour = "#D55E00") +
  geom_point(aes(shape = factor(seed)), size = 2.5, colour = "#2878A6", position = position_dodge(width = .35)) +
  geom_point(data = means, size = 3.7, colour = "#123B55") +
  labs(title = "MAE validation: recurrent dan Conv1D", subtitle = "Garis putus-putus: persistence; titik besar: rata-rata tiga seed", x = "MAE (°C)", y = NULL, shape = "Seed") + theme_bw(base_size = 12) + theme(legend.position = "bottom", panel.grid.minor = element_blank())
ggsave(file.path(p, "report_validation.png"), plot1, width = 10, height = 4.8, dpi = 150, bg = "white")
history$model <- factor(labels[history$model_id], levels = unname(labels))
history$mae_c <- history$val_loss * scale
plot2 <- ggplot(history, aes(epoch, mae_c, colour = factor(seed), group = seed)) +
  geom_hline(yintercept = vbase, linetype = "dashed", colour = "#D55E00") + geom_line() + geom_point(size = 1.6) +
  facet_wrap(~model, scales = "free_y", ncol = 2) + scale_x_continuous(breaks = 1:5) +
  labs(title = "MAE validation per epoch", subtitle = "Setiap seed dinilai pada seluruh jendela validation yang memenuhi syarat", x = "Epoch", y = "MAE (°C)", colour = "Seed") + theme_bw(base_size = 12) + theme(legend.position = "bottom", panel.grid.minor = element_blank())
ggsave(file.path(p, "report_curves.png"), plot2, width = 10, height = 7, dpi = 150, bg = "white")
tbase <- subset(baseline, split == "test" & baseline == "persistence")$mae * scale
tests$mae_c <- tests$test_mae * scale
plot3 <- ggplot(tests, aes(x = mae_c, y = "LSTM 64")) + geom_vline(xintercept = tbase, linetype = "dashed", colour = "#D55E00") +
  geom_point(aes(shape = factor(seed)), size = 3, colour = "#2878A6", position = position_dodge(width = .35)) +
  geom_point(data = data.frame(mae_c = mean(tests$mae_c)), aes(x = mae_c, y = "LSTM 64"), size = 4, colour = "#123B55", inherit.aes = FALSE) +
  coord_cartesian(xlim = c(2.35, 2.65)) + labs(title = "Hasil test model terpilih", subtitle = "Garis putus-putus: persistence; titik besar: rata-rata tiga seed", x = "MAE (°C)", y = NULL, shape = "Seed") + theme_bw(base_size = 12) + theme(legend.position = "bottom", panel.grid.minor = element_blank())
ggsave(file.path(p, "report_test.png"), plot3, width = 9, height = 3.8, dpi = 150, bg = "white")

# Later experiment: five models trained with the same three-epoch budget.
shortlist_dir <- "jena-temperature/results-test-shortlist"
shortlist <- read.csv(file.path(shortlist_dir, "test_results.csv"))
short_baseline <- read.csv(file.path(shortlist_dir, "test_baseline.csv"))
short_labels <- c(gru32 = "GRU 32", lstm64 = "LSTM 64", gru64 = "GRU 64",
                  cnn_gru32_gelu = "Conv1D + GRU 32 (GELU)", cnn_gru_book = "Conv1D + GRU (buku)")
shortlist$mae_c <- shortlist$test_mae * scale
short_means <- aggregate(mae_c ~ model_id, shortlist, mean)
short_means <- short_means[order(short_means$mae_c, decreasing = TRUE), ]
shortlist$model <- factor(short_labels[shortlist$model_id], levels = unname(short_labels[short_means$model_id]))
short_means$model <- factor(short_labels[short_means$model_id], levels = levels(shortlist$model))
short_base <- subset(short_baseline, baseline == "persistence")$mae * scale
plot4 <- ggplot(shortlist, aes(mae_c, model)) +
  geom_vline(xintercept = short_base, linetype = "dashed", colour = "#D55E00", linewidth = .8) +
  geom_point(aes(shape = factor(seed)), size = 2.6, colour = "#2878A6", position = position_dodge(width = .35)) +
  geom_point(data = short_means, size = 4, colour = "#123B55") +
  geom_text(data = short_means, aes(label = sprintf("%.2f", mae_c)), nudge_y = .23, size = 3.5, colour = "#123B55") +
  scale_x_continuous(expand = expansion(mult = c(.08, .08))) +
  labs(title = "Perbandingan lima model pada data test", subtitle = "Titik besar: rata-rata 3 seed; garis putus-putus: persistence (2,59 °C)",
       x = "MAE (°C): lebih kecil lebih baik", y = NULL, shape = "Seed") +
  theme_bw(base_size = 12) + theme(legend.position = "bottom", panel.grid.minor = element_blank())
ggsave(file.path(shortlist_dir, "top_models_test.png"), plot4, width = 10.5, height = 5.5, dpi = 160, bg = "white")
