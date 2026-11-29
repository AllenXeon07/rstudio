# Run from the rstudio/ root so Rscript activates its renv .Rprofile.
arguments <- commandArgs(trailingOnly = TRUE)
if (length(arguments) != 1L || !arguments %in% c("--smoke", "--full")) {
  stop("Usage from rstudio/: Rscript rnn-chicken-price/run.R --smoke or --full", call. = FALSE)
}
project <- "rnn-chicken-price"
if (!file.exists("renv.lock") || !file.exists(file.path(project, "R", "modeling.R"))) {
  stop("Run this script from the rstudio/ repository root.", call. = FALSE)
}
if (!requireNamespace("renv", quietly = TRUE) ||
    normalizePath(.libPaths()[1L]) != normalizePath(renv::paths$library())) {
  stop("Start Rscript from rstudio/ with its renv .Rprofile active.", call. = FALSE)
}
expected <- c(astsa = "2.5", quantmod = "0.4.29", zoo = "1.9-1",
              rnn = "1.9.1", ggplot2 = "4.0.4")
for (pkg in names(expected)) {
  installed <- suppressWarnings(utils::packageDescription(pkg, fields = "Version"))
  if (!identical(installed, unname(expected[pkg]))) {
    stop(sprintf("Package %s %s is required. Run renv::restore() in rstudio/.",
                 pkg, expected[pkg]), call. = FALSE)
  }
}

modeling_script <- file.path(project, "R", "modeling.R")
source(modeling_script, encoding = "UTF-8")

publish_outputs <- function(stage, project) {
  lock <- file.path(project, ".rnn-publish-lock")
  if (!dir.create(lock, showWarnings = FALSE)) {
    stop("Cannot acquire the output publish lock: ", lock)
  }
  outputs <- c("results", "report.md")
  saved <- replaced <- character()
  published <- FALSE
  on.exit({
    if (!published) {
      for (name in replaced) {
        if (!file.rename(file.path(project, name), file.path(stage, name))) {
          warning("Cannot move partial output back to ", stage)
        }
      }
      for (name in saved) {
        if (!file.rename(file.path(stage, paste0("previous-", name)), file.path(project, name))) {
          warning("Previous output retained under ", stage)
        }
      }
    }
    unlink(lock, recursive = TRUE)
  })
  for (name in outputs) {
    destination <- file.path(project, name)
    if (file.exists(destination)) {
      if (!file.rename(destination, file.path(stage, paste0("previous-", name)))) {
        stop("Cannot move previous output: ", destination)
      }
      saved <- c(saved, name)
    }
    if (!file.rename(file.path(stage, name), destination)) {
      stop("Cannot publish output: ", destination)
    }
    replaced <- c(replaced, name)
  }
  published <- TRUE
}

run_full <- function(chicken, project) {
  check_metrics()
  data <- chicken$lagged
  development <- data[development_rows, ]
  stopifnot(identical(data$date[test_rows], seq(as.Date("2016-02-01"), by = "month", length.out = 6L)))

  stage <- tempfile(pattern = ".rnn-run-", tmpdir = project)
  stopifnot(dir.create(stage))
  stage <- normalizePath(stage, winslash = "/")
  stopifnot(identical(dirname(stage), normalizePath(project, winslash = "/")))
  complete <- FALSE
  on.exit({
    if (complete) unlink(stage, recursive = TRUE)
  })
  results <- file.path(stage, "results")
  validation_work <- file.path(stage, "validation")
  stopifnot(dir.create(results), dir.create(validation_work))
  save_csv <- function(x, name) {
    utils::write.csv(x, file.path(results, paste0(name, ".csv")), row.names = FALSE, na = "")
  }
  trials <- run_validation(development, validation_work, modeling_script)
  ranking <- rank_configs(trials)
  stopifnot(nrow(trials) == 216L, !anyDuplicated(trials[c("config_id", "fold", "seed")]))
  save_csv(validation_folds(development), "validation_folds")
  save_csv(trials, "validation_trials")
  save_csv(ranking, "validation_ranking")
  if (!any(ranking$eligible)) {
    stop("No configuration completed all nine fits. See: ", file.path(results, "validation_trials.csv"))
  }
  selected <- ranking[1L, , drop = FALSE]
  save_csv(selected, "selected_config")
  message(sprintf("Selection frozen | %s | validation MAPE %.6f%%", selected$config_id,
                  selected$mean_mape_pct))

  test <- run_test(data, selected)
  book <- reproduce_book(data)
  predictions <- rbind(test, book$predictions)
  stopifnot(
    nrow(predictions) == 48L, !anyDuplicated(predictions[c("protocol", "model_id", "date")]),
    all(table(interaction(predictions$protocol, predictions$model_id, drop = TRUE)) == 6L)
  )

  source(file.path(project, "R", "reporting.R"), encoding = "UTF-8", local = TRUE)
  metrics <- summarise_predictions(predictions)
  save_csv(predictions, "test_predictions")
  save_csv(metrics, "test_mape")
  save_csv(book$comparison, "book_comparison")
  save_csv(book$diagnostics, "book_training_correlation")
  save_csv(book$loss, "book_training_loss")
  writeLines(c(trimws(capture.output(print(sessionInfo())), which = "right"), "", "Direct dependencies",
               paste(names(expected), expected)), file.path(results, "session-info.txt"), useBytes = TRUE)

  make_figures(chicken, book, test, metrics, ranking, selected, results)
  write_report(book, trials, ranking, selected, metrics, test, file.path(stage, "report.md"))

  publish_outputs(stage, project)
  complete <- TRUE
  message("Full run finished | results/ and report.md published")
}

chicken <- load_chicken()
if (arguments == "--smoke") {
  # Do not score February–July 2016 during development checks.
  run_smoke(chicken$lagged[development_rows, ])
} else {
  run_full(chicken, project)
}
