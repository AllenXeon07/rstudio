# Run from the rstudio repository root:
#   Rscript .\e-coli\run.R --smoke
#   Rscript .\e-coli\run.R --full
arguments <- commandArgs(trailingOnly = TRUE)
if (length(arguments) != 1L || !arguments %in% c("--smoke", "--full")) {
  stop("Usage: Rscript e-coli/run.R --smoke or --full", call. = FALSE)
}
if (!requireNamespace("tscount", quietly = TRUE)) {
  stop("Package 'tscount' is required. From rstudio/, run renv::install('tscount') then renv::snapshot().", call. = FALSE)
}

source("e-coli/R/modeling.R", encoding = "UTF-8")
source("e-coli/R/reporting.R", encoding = "UTF-8")

ecoli <- load_ecoli()
if (arguments == "--smoke") {
  run_smoke(ecoli)
} else {
  run_full(ecoli, "e-coli")
  source("e-coli/explore.R", encoding = "UTF-8", local = new.env(parent = globalenv()))
  source("e-coli/rolling.R", encoding = "UTF-8", local = new.env(parent = globalenv()))
  source("e-coli/recursive.R", encoding = "UTF-8", local = new.env(parent = globalenv()))
  message("Complete report published: e-coli/report.md")
}
