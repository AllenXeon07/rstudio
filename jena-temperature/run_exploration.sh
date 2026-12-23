#!/bin/sh
# Run from the project root in the RStudio container. Logs are redirected by the caller.
set -eu
export RENV_CONFIG_AUTOLOADER_ENABLED=false
export JENA_MODE=full JENA_EPOCHS=3 JENA_TRAIN_STEPS=100
export JENA_SEEDS=2018,2019,2020 JENA_VALIDATION_ONLY=true
export JENA_OUTPUT=jena-temperature/results-exploration
export JENA_PACF=none
export JENA_MODELS=cnn_book,gru_book,cnn_gru_book,lstm64,lstm32,rnn32,gru32,gru64,cnn_gru32,cnn_gru64,cnn_gru32_gelu,tcn,transformer,cnn_k3_relu,cnn_k5_relu,cnn_k7_relu,cnn_k9_relu,cnn_k5_gelu
echo "Starting full-window validation sweep: $(date -u)"
Rscript jena-temperature/jena_temperature.R
echo "Starting matched PACF ablation: $(date -u)"
export JENA_PACF=top JENA_MODELS=lstm64 JENA_OUTPUT=jena-temperature/results-pacf
Rscript jena-temperature/jena_temperature.R
echo "All exploration stages completed: $(date -u)"
