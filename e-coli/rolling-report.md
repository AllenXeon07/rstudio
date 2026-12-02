# Rolling evaluation and seasonal inputs

Five non-overlapping 26-week blocks precede the original 40-week holdout. Each model is fitted once at the beginning of each block; forecasts are one week ahead using observed lags as they become available. Lag 52 means 52 observations earlier, not necessarily the same epidemiological week. All methods share the same 130 targets.

The MLP uses eight tanh units, standard scaling fitted on each training period, learning rate 0.07, momentum 0.9 and 300 epochs. The Poisson regression uses log1p of lags 1 and 52 as predictors; it is a count-based baseline, not a full time-series count model. Last-week and 52-week seasonal naive forecasts provide simple benchmarks.

These blocks overlap previous validation periods and the MLP settings were selected using earlier results. Thus this is an exploratory historical comparison, not a fresh independent test. MAE and RMSE are in cases. MAPE divides by max(actual, 1), so zero counts use denominator 1.

| model | n | mae | rmse | mape_pct | spike_n | spike_mae |
| --- | --- | --- | --- | --- | --- | --- |
| last_week | 130 | 7.10 | 9.76 | 35.21 | 15 | 18.07 |
| mlp_lag1_4 | 130 | 7.47 | 12.91 | 32.33 | 15 | 30.21 |
| poisson | 130 | 7.61 | 12.94 | 34.91 | 15 | 29.75 |
| mlp_lag52 | 130 | 8.38 | 14.95 | 34.58 | 15 | 35.14 |
| seasonal_52 | 130 | 12.85 | 20.41 | 57.19 | 15 | 36.87 |

The four-lag MLP has the lowest overall MAPE, while last-week naive has the lowest MAE and RMSE. Adding lag 52 increases the MLP's overall error on all three metrics in this experiment. The outcome depends on the error measure, and five blocks are too few to establish a universal winner.

A spike is an actual count above the 95th percentile of the corresponding fold's training counts. Spike MAE measures the error only on those weeks; this is a descriptive threshold, not a real-time outbreak alarm. The third block contains the 2011 surge: on week 21, cases rose from 6 to 43, so even the last-week baseline missed the initial jump. It adapted as subsequent counts became available. The models use observed recent counts and cannot anticipate an abrupt shift without advance information.

[Predictions](results/rolling_predictions.csv) | [Metrics by fold](results/rolling_fold_metrics.csv) | [Spike observations](results/rolling_spikes.csv)
