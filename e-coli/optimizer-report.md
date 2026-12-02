# Learning rate, momentum, and normalization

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
