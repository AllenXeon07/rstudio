# Render the saved Keras models using keras.utils.plot_model and Graphviz.
library(keras3)
keras_py <- reticulate::import("keras")
model_dir <- "jena-temperature/results-test-shortlist"
ids <- c("gru32", "lstm64", "gru64", "cnn_gru32_gelu", "cnn_gru_book")
stopifnot(nzchar(Sys.which("dot")), reticulate::py_module_available("pydot"))
for (id in ids) {
  model <- load_model(file.path(model_dir, sprintf("%s_seed_2018.keras", id)), compile = FALSE)
  file <- file.path(model_dir, sprintf("keras_plot_%s.png", id))
  keras_py$utils$plot_model(model, to_file = file, show_shapes = TRUE,
                            show_layer_names = TRUE, show_layer_activations = TRUE,
                            rankdir = "TB", dpi = 150L)
  stopifnot(file.exists(file), file.info(file)$size > 0)
  message("Created ", file)
}
