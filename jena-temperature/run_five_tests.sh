#!/bin/sh
# Comparable test evaluations for the five shortlisted configurations.
export RENV_CONFIG_AUTOLOADER_ENABLED=false
export JENA_MODE=full JENA_EPOCHS=3 JENA_TRAIN_STEPS=100 JENA_SEEDS=2018,2019,2020
export JENA_PACF=none JENA_OUTPUT=jena-temperature/results-test-shortlist
export JENA_MODELS=lstm64,gru32,gru64,cnn_gru32_gelu,cnn_gru_book
echo "Starting shortlisted model tests: $(date -u)"
Rscript jena-temperature/evaluate_all.R
status=$?
if [ "$status" -eq 0 ]; then
  echo "JOB COMPLETE: all five configurations were evaluated."
else
  echo "JOB FAILED: exit status $status; inspect earlier log messages."
fi
exit "$status"
