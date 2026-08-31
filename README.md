# Chicago Burglary: Spatio-Temporal Risk Analysis and Forecasting

[![English](https://img.shields.io/badge/Language-English-2563eb)](README.md)
[![简体中文](https://img.shields.io/badge/语言-简体中文-dc2626)](README.zh-CN.md)

[![R pipeline](https://github.com/hyzhu711-oss/STDM_Chicago_Burglary_Analysis/actions/workflows/r-pipeline.yml/badge.svg)](https://github.com/hyzhu711-oss/STDM_Chicago_Burglary_Analysis/actions/workflows/r-pipeline.yml)

An end-to-end R project that turns 48,351 geocoded burglary incidents into a
prospectively validated hotspot surface and a one-week-ahead community-level
forecasting benchmark. The project emphasizes temporal holdouts, rolling-origin
evaluation, spatial diagnostics, and reproducibility rather than in-sample fit.

## Key results

| Evaluation | Result |
|---|---:|
| Top 1% KDE area, trained on 2020-2024 | Captured 5.47% of 2025 incidents; PAI = 5.46 |
| Top 5% KDE area, trained on 2020-2024 | Captured 17.88% of 2025 incidents; PAI = 3.58 |
| Best 2025 RMSE / MAE | Linear spatio-temporal: 1.861 / 1.300 |
| Improvement over seasonal naive | RMSE 24.0%; MAE 22.7% |
| Four-window rolling mean RMSE | Linear spatio-temporal 1.617 vs seasonal naive 2.267 |
| Best 2025 Poisson deviance | Negative Binomial: 1.382 |
| Global Moran's I of mean weekly density | 0.485; permutation p = 0.0001 |
| Best-model residual Moran's I | 0.096; permutation p = 0.0646 |

The Local Moran analysis also demonstrates why multiplicity correction matters:
13 community areas are significant at an unadjusted permutation p-value of 0.05,
but none remain significant after Benjamini-Hochberg FDR correction.

![Prospective hotspot validation](outputs/maps/prospective_hotspot_validation_5pct.png)

## Research questions

1. Are historical burglary hotspots spatially persistent in a genuinely future year?
2. How much do lagged neighbouring-community counts improve one-week-ahead forecasts?
3. Do flexible machine-learning models consistently beat transparent statistical models?
4. Does spatial autocorrelation remain in out-of-time model residuals?

## What changed from a standard crime EDA

- KDE is calculated in EPSG:26916, with metre-based data-driven bandwidths and
  boundary-masked grid cells.
- Historical hotspot maps are evaluated prospectively against 9,701 incidents
  recorded in 2025 using hit rate and Predictive Accuracy Index (PAI).
- The weekly panel includes leakage-safe temporal lags and Queen-contiguous
  neighbour lags.
- Models are compared against previous-week and 52-week seasonal naive forecasts.
- A four-window rolling-origin backtest is kept separate from the final 2025 holdout.
- Local Moran's I uses 9,999 conditional permutations and reports both unadjusted
  and BH-FDR-adjusted results.
- Residual Moran's I tests whether each forecast model leaves systematic spatial
  error behind.

## Analysis design

```text
Chicago crime snapshot + community boundaries
                    |
                    v
       clean, validate and spatialise
                    |
          +---------+----------+
          |                    |
          v                    v
  projected KDE          77 x 312 weekly panel
  2020-2024 fit          temporal + neighbour lags
  2025 validation                  |
          |                        v
    hit rate / PAI       naive / LM / NB / RF
                                   |
                         rolling backtest + 2025 holdout
                                   |
                         residual Moran diagnostics
```

## Model benchmark

The project compares five models on identical community-week observations:

1. Previous-week naive forecast.
2. 52-week seasonal naive forecast.
3. Linear spatio-temporal model.
4. Negative Binomial model for over-dispersed counts.
5. Random Forest with permutation importance.

![Rolling-origin model comparison](outputs/figures/rolling_backtest_model_comparison.png)

The transparent linear model has the lowest 2025 RMSE and MAE, while the
Negative Binomial model has the lowest count deviance. This is treated as a
model-selection result, not as evidence that one algorithm dominates every loss
function.

## Reproduce the project

Requirements:

- R 4.3 or newer; developed with R 4.5.1.
- Packages listed in `DESCRIPTION`.

Install the required packages:

```r
required <- c(
  "tidyverse", "lubridate", "janitor", "sf", "readr",
  "MASS", "spdep", "ranger", "ggplot2"
)
install.packages(setdiff(required, rownames(installed.packages())))
```

Run the complete workflow and integrity checks:

```r
source("main.R")
source("tests/run_checks.R")
```

GitHub Actions repeats the same pipeline on every push and pull request.

## Repository structure

```text
main.R                         # full orchestration
src/
  01_read_and_clean_crime.R
  02_eda_time.R
  03_eda_space.R
  04_kde_hotspots.R            # projected, masked KDE
  04a_hotspot_validation.R     # 2020-2024 -> 2025 validation
  05_build_weekly_panel.R
  05a_moran_autocorr.R         # permutation tests + FDR
  06_feature_engineering.R     # temporal and neighbour lags
  07_model_baseline.R          # naive and linear baselines
  08_model_rf.R
  08a_model_negative_binomial.R
  09_backtest_models.R
  10_compare_models.R
  11_residual_spatial_diagnostics.R
tests/run_checks.R
docs/MODEL_CARD.md
data_raw/README.md
outputs/{figures,maps,tables}/
```

## Main outputs

- `outputs/tables/prospective_hotspot_validation.csv`
- `outputs/tables/rolling_backtest_summary.csv`
- `outputs/tables/model_comparison_metrics.csv`
- `outputs/tables/residual_moran_by_model.csv`
- `outputs/tables/local_moran_community_values.csv`
- `outputs/maps/prospective_hotspot_validation_5pct.png`
- `outputs/figures/rolling_backtest_model_comparison.png`

## Data and responsible use

The source is the City of Chicago [Crimes - 2001 to Present](https://data.cityofchicago.org/Public-Safety/Crimes-2001-to-Present/ijzp-q8t2)
dataset. It records reported incidents, not the true incidence of burglary. Records
can be revised and reporting rates can vary by place and time.

This repository is a research and portfolio project. It is not an individual risk
model or a stand-alone basis for police deployment. See the
[data provenance note](data_raw/README.md) and [model card](docs/MODEL_CARD.md)
for limitations and responsible-use guidance.
