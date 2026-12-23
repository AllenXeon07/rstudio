#!/bin/sh
# Launch inside the existing Docker container from the project root.
set -eu
export RENV_CONFIG_AUTOLOADER_ENABLED=false
export JENA_MODE=full JENA_EPOCHS=3 JENA_TRAIN_STEPS=100 JENA_SEEDS=2018,2019,2020
export JENA_OUTPUT=jena-temperature/results-test-2h-pacf JENA_PACF=top
echo "Starting PACF test evaluation: $(date -u)"
Rscript jena-temperature/evaluate_all.R
export JENA_OUTPUT=jena-temperature/results-test-2h JENA_PACF=none
echo "Starting all-model test evaluation: $(date -u)"
Rscript jena-temperature/evaluate_all.R
echo "All test evaluations completed: $(date -u)"
