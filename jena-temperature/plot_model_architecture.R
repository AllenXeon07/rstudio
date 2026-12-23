# Architecture diagram of the five saved shortlisted models.
library(keras3)
library(ggplot2)
model_dir <- "jena-temperature/results-test-shortlist"
specs <- list(
  gru32 = list(title = "GRU 32 · 4.641 parameter", total = 4641L, layers = c("Input\n240 × 14", "GRU 32\n→ 32", "Dense linear\n→ 1"), types = c("input", "recurrent", "output")),
  lstm64 = list(title = "LSTM 64 · 20.289 parameter", total = 20289L, layers = c("Input\n240 × 14", "LSTM 64\n→ 64", "Dense linear\n→ 1"), types = c("input", "recurrent", "output")),
  gru64 = list(title = "GRU 64 · 15.425 parameter", total = 15425L, layers = c("Input\n240 × 14", "GRU 64\n→ 64", "Dense linear\n→ 1"), types = c("input", "recurrent", "output")),
  cnn_gru32_gelu = list(title = "Conv1D + GRU 32 (GELU) · 13.793 parameter", total = 13793L, layers = c("Input\n240 × 14", "Conv1D k=5\nGELU → 236 × 32", "Max pool 3\n→ 78 × 32", "Conv1D k=5\nGELU → 74 × 32", "GRU 32\n→ 32", "Dense linear\n→ 1"), types = c("input", "conv", "pool", "conv", "recurrent", "output")),
  cnn_gru_book = list(title = "Conv1D + GRU (buku) · 13.793 parameter", total = 13793L, layers = c("Input\n240 × 14", "Conv1D k=5\nReLU → 236 × 32", "Max pool 3\n→ 78 × 32", "Conv1D k=5\nReLU → 74 × 32", "GRU 32\n→ 32", "Dense linear\n→ 1"), types = c("input", "conv", "pool", "conv", "recurrent", "output"))
)
for (id in names(specs)) {
  model <- load_model(file.path(model_dir, sprintf("%s_seed_2018.keras", id)), compile = FALSE)
  stopifnot(as.integer(model$count_params()) == specs[[id]]$total,
            length(model$layers) == length(specs[[id]]$layers) - 1L)
}
boxes <- do.call(rbind, lapply(names(specs), function(id) {
  s <- specs[[id]]
  data.frame(model_id = id, model = s$title, position = seq_along(s$layers), label = s$layers, type = s$types)
}))
boxes$model <- factor(boxes$model, levels = vapply(specs, `[[`, character(1), "title"))
arrows <- boxes[duplicated(boxes$model, fromLast = TRUE), ]
plot <- ggplot(boxes, aes(x = position, y = 0)) +
  geom_segment(data = arrows, aes(x = position + .44, xend = position + .56, y = 0, yend = 0),
               arrow = grid::arrow(length = grid::unit(.12, "inches"), type = "closed"), colour = "#64748B") +
  geom_tile(aes(fill = type), width = .86, height = .65, colour = "#A8B7C7", linewidth = .35) +
  geom_text(aes(label = label), size = 3.25, lineheight = 1.1) + facet_wrap(~model, ncol = 1, strip.position = "top") +
  scale_fill_manual(values = c(input = "#E8F1FA", conv = "#D9EAF2", pool = "#EDF2F4", recurrent = "#DDEBDD", output = "#F7E9D6"), guide = "none") +
  scale_x_continuous(limits = c(.5, 6.5), breaks = NULL) +
  labs(title = "Arsitektur lima model prakiraan suhu", subtitle = "Input: 10 hari, disampel setiap 30 menit · Output: satu suhu terstandar 24 jam kemudian",
       caption = "Conv1D tanpa padding; jumlah parameter dihitung dari model seed 2018 yang tersimpan.") +
  theme_void(base_size = 12) + theme(strip.text = element_text(hjust = 0, face = "bold", size = 11),
    plot.title = element_text(face = "bold", size = 16), plot.subtitle = element_text(margin = margin(t = 6, b = 8)),
    plot.caption = element_text(hjust = 0, margin = margin(t = 8)), panel.spacing = grid::unit(.35, "lines"))
ggsave(file.path(model_dir, "model_architectures.png"), plot, width = 14, height = 9, dpi = 160, bg = "white")
write.csv(boxes, file.path(model_dir, "model_architecture_layers.csv"), row.names = FALSE)
