# E. coli MLP forecasting

This is a feed-forward, multi-layer perceptron counterpart to `rnn-chicken-price`. It uses `tscount::ecoli`, follows the source text's PACF-guided four input lags, compares several hidden-layer layouts (including `10+2` and `10` from the text), validates chronologically, and evaluates once on its final 40-week holdout.

`tscount` is installed by the project Docker image. From the repository root:

```powershell
docker compose up -d --build
docker compose exec -T -w /home/rstudio/project rstudio Rscript e-coli/run.R --smoke
docker compose exec -T -w /home/rstudio/project rstudio Rscript e-coli/run.R --full
```

`--full` generates [report.md](report.md) and the CSV and plot artifacts in `results/`. The report combines the architecture, optimization, and rolling comparisons.
