# Model card

## Intended use

This project is a retrospective research benchmark for one-week-ahead burglary
count forecasting at Chicago community-area level and for evaluating whether
historical KDE hotspots persist into a future year. It is designed to demonstrate
spatio-temporal analysis, validation, and reproducible geospatial workflows.

It is **not** an individual risk model, a causal analysis, or a stand-alone system
for police deployment.

## Training and evaluation design

- Observational unit: community area x week.
- Panel size: 77 areas x 312 weeks = 24,024 rows.
- Forecast features: lagged counts, trailing means, calendar variables, community
  fixed effects, and lagged Queen-contiguous neighbour counts.
- Rolling backtest: four non-overlapping 13-week test windows in 2023 and 2024.
- Final holdout: all eligible 2025 community-week observations.
- Hotspot validation: KDE fitted on 2020-2024 incidents and tested on 2025 incidents.

## Models

1. Previous-week naive forecast.
2. 52-week seasonal naive forecast.
3. Linear spatio-temporal model.
4. Negative Binomial count model.
5. Random Forest with permutation importance.

## Main results

On the 2025 holdout, the linear spatio-temporal model achieved RMSE 1.861 and
MAE 1.300, improving on the seasonal naive model by 24.0% and 22.7%,
respectively. The Negative Binomial model achieved the lowest Poisson deviance
(1.382). In the four-window rolling backtest, the linear model achieved mean
RMSE 1.617 compared with 2.267 for the seasonal naive model.

The top 1% of KDE risk cells fitted on 2020-2024 captured 5.47% of 2025
incidents (PAI 5.46). The top 5% captured 17.88% (PAI 3.58).

## Limitations

- The target is recorded burglary, which combines true incidence and reporting.
- Community areas are heterogeneous and can mask within-area variation.
- The 2020-2021 pandemic period is a structural disruption.
- Socioeconomic, weather, land-use, and housing exposure variables are not yet
  included.
- Predictions are associational. They do not measure the effect of an intervention.
- Local Moran findings are sensitive to multiple testing: 13 areas are significant
  with unadjusted permutation p-values, but none survive BH-FDR correction.

## Responsible interpretation

Use the predictions to study aggregate persistence, model error, and data quality.
Any operational use would require stakeholder review, reporting-bias assessment,
fairness evaluation, uncertainty quantification, and validation on newly arriving
data.
