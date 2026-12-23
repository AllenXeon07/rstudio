# Retrain each previously explored configuration and evaluate identical test rows.
# JENA_PACF and JENA_OUTPUT select the matching feature set and output directory.
Sys.setenv(JENA_DEFINITIONS_ONLY = "true", JENA_VALIDATION_ONLY = "true")
source("jena-temperature/jena_temperature.R")
source_summary <- if (cfg$pacf == "top") "jena-temperature/results-pacf/validation_summary.csv" else "jena-temperature/results-exploration/validation_summary.csv"
selection <- read.csv(source_summary)
if (nzchar(Sys.getenv("JENA_MODELS", ""))) selection <- selection[selection$model_id %in% models, , drop = FALSE]
stopifnot(nrow(selection) > 0)
stopifnot(all(selection$model_id %in% models), all(selection$selected_epochs > 0))
test_baseline <- data.frame(split = "test", baseline = c("persistence", "daily"),
  mae = c(baseline_mae(new_test_gen(), test_steps), baseline_mae(new_test_gen(), test_steps, TRUE)))
save_csv(test_baseline, "test_baseline")
rows <- list()
for (i in seq_len(nrow(selection))) for (seed in cfg$seeds) {
  id <- selection$model_id[i]; epochs <- selection$selected_epochs[i]
  message(sprintf("TEST %s / seed %d / %d epochs", id, seed, epochs))
  clear_session(); set_random_seed(seed)
  model <- build_model(id)
  started <- proc.time()[["elapsed"]]
  final_gen <- make_generator(1L, val_end, TRUE)
  fit(model, final_gen, steps_per_epoch = cfg$train_steps, epochs = epochs, verbose = 2)
  model_file <- file.path(out, sprintf("%s_seed_%d.keras", id, seed))
  save_model(model, model_file, overwrite = FALSE)
  message("MODEL SAVED: ", model_file)
  mae <- fixed_mae(model, new_test_gen(), test_steps)
  rows[[length(rows) + 1L]] <- data.frame(model_id = id, seed = seed, epochs = epochs,
    test_mae = mae, seconds = proc.time()[["elapsed"]] - started)
  save_csv(do.call(rbind, rows), "test_results_partial")
  message(sprintf("TEST RESULT %s / seed %d: MAE %.6f", id, seed, mae))
}
tests <- do.call(rbind, rows)
summary <- do.call(rbind, lapply(split(tests, tests$model_id), function(x) data.frame(
  model_id = x$model_id[1], epochs = x$epochs[1], test_mae_mean = mean(x$test_mae),
  test_mae_sd = sd(x$test_mae), seconds_mean = mean(x$seconds))))
summary <- summary[order(summary$test_mae_mean), ]; rownames(summary) <- NULL
save_csv(tests, "test_results"); save_csv(summary, "test_summary")
writeLines(capture.output(sessionInfo()), file.path(out, "session-info.txt"))
message("TEST STAGE DONE: ", normalizePath(out))
