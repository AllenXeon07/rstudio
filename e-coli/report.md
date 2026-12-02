# Forecasting E. coli cases with a feed-forward MLP

This project forecasts weekly `tscount::ecoli` cases. The selected MLP is **M02** (hidden layers: **8**) with holdout MAPE **41.677%**.

## Data and reproducibility

The data are `ecoli` from the `tscount` R package: weekly reported Escherichia coli infections in North Rhine-Westphalia, Germany, from January 2001 to May 2013. The project Docker image installs `tscount`; run these commands from the repository root:

```powershell
docker compose up -d --build
docker compose exec -T -w /home/rstudio/project rstudio Rscript e-coli/run.R --smoke
docker compose exec -T -w /home/rstudio/project rstudio Rscript e-coli/run.R --full
```

## PACF determines the inputs

PACF is computed only from the first 606 raw observations, preventing test leakage. Following the book's interpretation—that the first four partial autocorrelations are around or above 10%—the model uses lags **1, 2, 3, 4**. The MLP therefore has **4 input nodes**.

![Weekly cases](results/01_cases.png)

![PACF and selected inputs](results/02_pacf.png)

## Hidden-layer experiment

A feed-forward multilayer perceptron (not an RNN) is trained on min–max-scaled case counts with tanh hidden units and a linear output. It tests one, two, and three hidden layers: `4`, `8`, `10`, `12`, `10+2`, `12+6`, and `16+8+4`. `10+2` is the book's two-layer reference; `10` is its one-layer comparator. The notation `12+6`, for example, means 12 nodes in the first hidden layer and 6 in the second. To isolate the hidden-layer decision, every layout uses learning rate 0.03 and 300 epochs, and is evaluated over three expanding time-series folds and two seeds. Selection is based only on mean validation MAPE.

| config_id | architecture | learning_rate | epochs | hidden_layers | total_nodes | mean_mape_pct |
| --- | --- | --- | --- | --- | --- | --- |
| M02 | 8 | 0.03 | 300 | 1 |  8 | 30.049% |
| M04 | 12 | 0.03 | 300 | 1 | 12 | 30.482% |
| M03 | 10 | 0.03 | 300 | 1 | 10 | 30.777% |
| M01 | 4 | 0.03 | 300 | 1 |  4 | 31.595% |
| M07 | 16+8+4 | 0.03 | 300 | 3 | 28 | 32.085% |
| M05 | 10+2 | 0.03 | 300 | 2 | 12 | 32.139% |
| M06 | 12+6 | 0.03 | 300 | 2 | 18 | 32.257% |

![Selected MLP architecture](results/06_mlp_architecture.png)

The diagram shows the selected architecture from the original comparison. Each input is an observed lagged case count; the hidden nodes apply tanh, and the linear output is converted back to the case-count scale.

![Validation comparison](results/03_validation_mape.png)

## Original architecture experiment: holdout evaluation

The final 40 weeks were held out until the architecture was frozen for this original experiment. Forecasts are one week ahead: every test-row lag contains values available before that target week. The last-week baseline is included for context.

| Model | MAPE (%) |
| --- | --- |
| selected_mlp | 41.677 |
| naive_last_week | 42.495 |

![Holdout forecasts](results/04_test_forecast.png)

![Training loss](results/05_training_loss.png)

Detailed artifacts: [PACF](results/pacf.csv), [selected lags](results/selected_input_lags.csv), [validation trials](results/validation_trials.csv), [ranking](results/validation_ranking.csv), [selected configuration](results/selected_config.csv), [test predictions](results/test_predictions.csv), and [test MAPE](results/test_mape.csv).

## Learning rate, momentum, and normalization

The 8-node architecture is fixed to compare four learning rates (0.001, 0.01, 0.03, 0.07), three momentum values (0, 0.5, 0.9), and min-max versus z-score normalization. Each combination uses 300 full-batch epochs, three expanding 13-week validation folds, and two seeds. Scalers are fitted separately on each fold's training data, for both inputs and target.

The lowest mean validation MAPE is 26.786% for learning rate 0.070, momentum 0.9, and standard normalization. Standard deviation across the six fits is 1.152 percentage points.

Momentum carries a fraction of the previous weight update forward; its effect depends on the learning rate and normalization. Min-max maps training values to a unit range; z-score centers them and divides by the training standard deviation. Validation values can fall outside the training range.

The final test period was already inspected in the earlier architecture experiment, so it is not an untouched test for this follow-up selection. These results describe validation performance, not an independent estimate of generalization.

| config_id | architecture | epochs | learning_rate | momentum | normalization | completed_fits | eligible | mean_mape_pct | sd_mape_pct |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| H24 | 8 | 300 | 0.070 | 0.9 | standard | 6 | TRUE | 26.786 | 1.152 |
| H14 | 8 | 300 | 0.010 | 0.0 | standard | 6 | TRUE | 26.990 | 1.036 |
| H21 | 8 | 300 | 0.001 | 0.9 | standard | 6 | TRUE | 27.004 | 1.034 |
| H11 | 8 | 300 | 0.030 | 0.9 | minmax | 6 | TRUE | 27.033 | 1.566 |
| H18 | 8 | 300 | 0.010 | 0.5 | standard | 6 | TRUE | 27.108 | 0.851 |
| H15 | 8 | 300 | 0.030 | 0.0 | standard | 6 | TRUE | 27.259 | 0.755 |
| H12 | 8 | 300 | 0.070 | 0.9 | minmax | 6 | TRUE | 27.286 | 1.328 |
| H19 | 8 | 300 | 0.030 | 0.5 | standard | 6 | TRUE | 27.423 | 0.690 |
| H16 | 8 | 300 | 0.070 | 0.0 | standard | 6 | TRUE | 27.441 | 0.672 |
| H17 | 8 | 300 | 0.001 | 0.5 | standard | 6 | TRUE | 27.486 | 3.787 |
| H20 | 8 | 300 | 0.070 | 0.5 | standard | 6 | TRUE | 27.496 | 0.418 |
| H22 | 8 | 300 | 0.010 | 0.9 | standard | 6 | TRUE | 27.537 | 0.635 |
| H23 | 8 | 300 | 0.030 | 0.9 | standard | 6 | TRUE | 27.579 | 0.887 |
| H08 | 8 | 300 | 0.070 | 0.5 | minmax | 6 | TRUE | 27.642 | 3.139 |
| H10 | 8 | 300 | 0.010 | 0.9 | minmax | 6 | TRUE | 28.389 | 4.079 |
| H13 | 8 | 300 | 0.001 | 0.0 | standard | 6 | TRUE | 28.866 | 5.143 |
| H04 | 8 | 300 | 0.070 | 0.0 | minmax | 6 | TRUE | 28.948 | 4.665 |
| H07 | 8 | 300 | 0.030 | 0.5 | minmax | 6 | TRUE | 29.192 | 4.950 |
| H03 | 8 | 300 | 0.030 | 0.0 | minmax | 6 | TRUE | 30.049 | 5.718 |
| H06 | 8 | 300 | 0.010 | 0.5 | minmax | 6 | TRUE | 30.353 | 5.995 |
| H02 | 8 | 300 | 0.010 | 0.0 | minmax | 6 | TRUE | 30.641 | 6.272 |
| H09 | 8 | 300 | 0.001 | 0.9 | minmax | 6 | TRUE | 30.666 | 6.284 |
| H05 | 8 | 300 | 0.001 | 0.5 | minmax | 6 | TRUE | 31.059 | 5.409 |
| H01 | 8 | 300 | 0.001 | 0.0 | minmax | 6 | TRUE | 42.730 | 13.654 |

[Individual fits](results/optimizer_trials.csv) | [Ranking](results/optimizer_ranking.csv)

## Rolling evaluation and seasonal inputs

Five non-overlapping 26-week blocks precede the original 40-week holdout. Each model is fitted once at the beginning of each block; forecasts are one week ahead using observed lags as they become available. Lag 52 means 52 observations earlier, not necessarily the same epidemiological week. All methods share the same 130 targets.

All MLPs use eight tanh units, standard scaling fitted on each training period, learning rate 0.07, momentum 0.9, 300 epochs and the same seed. Input sets are lags 1-4; lags 1-4 plus 52; quarterly lags 1-4, 13-17 and 26; half-year lags 1-4, 26-30 and 52; annual lags 1-4, 52-56 and 104; and all 52 lags from 1 through 52. Periods of 13, 26 and 52 observations are approximations to calendar quarters, half-years and years. To make the comparison fair, every model uses the same training targets beginning after lag 104 and the same test targets. This reduces training history for the smaller models. The seasonal lags are predictors, not seasonal differencing as in SARIMA. The Poisson regression uses log1p of lags 1 and 52; last-week and 52-week seasonal naive forecasts provide benchmarks.

These blocks overlap previous validation periods and the MLP settings were selected using earlier results. Thus this is an exploratory historical comparison, not a fresh independent test. MAE and RMSE are in cases. MAPE divides by max(actual, 1), so zero counts use denominator 1.

| model | n | mae | rmse | mape_pct | spike_n | spike_mae |
| --- | --- | --- | --- | --- | --- | --- |
| last_week | 130 | 7.10 | 9.76 | 35.21 | 15 | 18.07 |
| mlp_lag1_4 | 130 | 7.62 | 13.30 | 32.97 | 15 | 31.04 |
| poisson | 130 | 7.71 | 13.00 | 35.78 | 15 | 29.84 |
| mlp_lag52 | 130 | 7.98 | 14.03 | 33.81 | 15 | 31.93 |
| mlp_seasonal | 130 | 8.83 | 15.10 | 38.49 | 15 | 32.95 |
| mlp_quarter | 130 | 9.52 | 15.31 | 41.15 | 15 | 35.56 |
| mlp_semester | 130 | 9.52 | 15.31 | 42.91 | 15 | 34.09 |
| mlp_full52 | 130 | 11.65 | 17.17 | 53.22 | 15 | 34.58 |
| seasonal_52 | 130 | 12.85 | 20.41 | 57.19 | 15 | 36.87 |

The lowest overall MAE is 7.10 cases (last_week); the lowest MAPE is 32.97% (mlp_lag1_4). These are exploratory comparisons with a single initialization per fold, so differences can reflect initialization as well as the input structure. Five blocks are too few to establish a universal winner.

A spike is an actual count above the 95th percentile of the corresponding fold's training counts. Spike MAE measures the error only on those weeks; this is a descriptive threshold, not a real-time outbreak alarm. The third block contains the 2011 surge: on week 21, cases rose from 6 to 43, so even the last-week baseline missed the initial jump. It adapted as subsequent counts became available. The models use observed recent counts and cannot anticipate an abrupt shift without advance information.

[Predictions](results/rolling_predictions.csv) | [Metrics by fold](results/rolling_fold_metrics.csv) | [Spike observations](results/rolling_spikes.csv)

## Fixed-origin multi-week forecast

The selected original MLP forecasts all 40 test weeks from the last development week. Each prediction is fed back as an input for later horizons; no actual test counts are used as inputs. The one-step comparison uses the same fitted model but receives actual earlier test counts. The fixed-origin naive forecast repeats the final observed development count. The first MLP prediction is identical under both protocols.

| model | mae | rmse | mape_pct |
| --- | --- | --- | --- |
| recursive_mlp | 8.61 | 11.11 | 45.30 |
| one_step_mlp | 7.64 | 9.57 | 41.68 |
| fixed_origin_naive | 8.80 | 11.52 | 44.83 |

![Recursive and one-step forecasts](results/recursive_forecast.png)

This is a retrospective comparison on the previously inspected test period, not a new independent evaluation. Predictions are continuous and clipped to zero when negative. [Weekly predictions](results/recursive_predictions.csv) | [Metrics](results/recursive_metrics.csv)
