# Spatio-Temporal Analysis and Short-Term Forecasting of Burglary in Chicago

## Overview
This project analyses and forecasts burglary incidents in Chicago using geolocated and time-stamped crime data. The workflow includes data cleaning, exploratory spatio-temporal analysis, hotspot detection using kernel density estimation (KDE), spatial autocorrelation analysis using Global Moran’s I and Local Moran’s I, construction of a weekly community-area panel, feature engineering, and predictive modelling using a baseline linear model and a Random Forest model.

The code is written in R and is designed to reproduce the main results reported in the coursework report.

## Project structure
The project folder should contain the following structure:

- `main.R`
- `src/`
  - `01_read_and_clean_crime.R`
  - `02_eda_time.R`
  - `03_eda_space.R`
  - `04_kde_hotspots.R`
  - `05_build_weekly_panel.R`
  - `05a_moran_autocorr.R`
  - `06_feature_engineering.R`
  - `07_model_baseline.R`
  - `08_model_rf.R`
  - `09_compare_models.R`
- `data_raw/`
- `data_processed/`
- `outputs/`
  - `figures/`
  - `maps/`
  - `tables/`

## Input data
Two input files are required in the `data_raw/` folder:

1. `chicago_burglary_2020_2025_snapshot.csv`  
   This is the filtered Chicago burglary dataset used in the project.

2. `chicago_community_areas.geojson`  
   This contains the Chicago community area boundaries used for choropleth mapping and Moran’s I analysis.

## Software requirements
The code was developed in:

- R version 4.5.1
- RStudio

The following R packages are required:

- `tidyverse`
- `lubridate`
- `janitor`
- `sf`
- `readr`
- `here`
- `MASS`
- `spdep`
- `ranger`
- `ggplot2`

Install missing packages using:

```r
install.packages(c(
  "tidyverse",
  "lubridate",
  "janitor",
  "sf",
  "readr",
  "here",
  "MASS",
  "spdep",
  "ranger",
  "ggplot2"
))
```

## How to run the code

### Option 1: Run the full workflow
Open the project in RStudio, make sure the working directory is set to the project root, and run:

```r
source("main.R")
```

This executes the complete workflow and reproduces the main outputs used in the coursework report.

### Option 2: Run the scripts step by step
If preferred, the scripts can be run in sequence:

```r
source("src/01_read_and_clean_crime.R")
source("src/02_eda_time.R")
source("src/03_eda_space.R")
source("src/04_kde_hotspots.R")
source("src/05_build_weekly_panel.R")
source("src/05a_moran_autocorr.R")
source("src/06_feature_engineering.R")
source("src/07_model_baseline.R")
source("src/08_model_rf.R")
source("src/09_compare_models.R")
```

## Workflow summary

### Step 1. Data cleaning
`01_read_and_clean_crime.R` reads the raw burglary CSV file, cleans variable names, parses dates, removes missing coordinates, filters the study period, and saves cleaned data objects.

Main outputs:
- `data_processed/crime_clean.rds`
- `data_processed/crime_points_sf.rds`

### Step 2. Temporal exploratory analysis
`02_eda_time.R` creates yearly, monthly, weekly, weekday, hourly, and weekday-hour summaries and figures.

Main outputs:
- temporal summary tables in `outputs/tables/`
- temporal figures in `outputs/figures/`

### Step 3. Spatial exploratory analysis
`03_eda_space.R` creates:
- burglary point distribution map
- 2D binned spatial intensity map
- community-area burglary counts
- community-area choropleth map

Main outputs:
- `outputs/maps/eda_burglary_points.png`
- `outputs/maps/eda_burglary_bin2d.png`
- `outputs/maps/eda_community_area_choropleth.png`

### Step 4. KDE hotspot analysis
`04_kde_hotspots.R` applies kernel density estimation to identify burglary hotspots and generates:
- KDE density map
- KDE contour map
- top 1% hotspot cells map

Main outputs:
- `outputs/maps/kde_burglary_density.png`
- `outputs/maps/kde_burglary_contours.png`
- `outputs/maps/kde_top1pct_hotspots.png`

### Step 5. Weekly panel construction
`05_build_weekly_panel.R` aggregates burglary counts to a `community_area × week` panel, removes incomplete first and last weeks, and saves the weekly panel dataset.

Main outputs:
- `data_processed/burglary_weekly_panel.rds`
- `outputs/tables/burglary_weekly_panel.csv`
- `outputs/tables/weekly_panel_summary.csv`

### Step 6. Spatial and temporal autocorrelation analysis
`05a_moran_autocorr.R` calculates:
- Global Moran’s I for mean weekly burglary density
- Local Moran’s I by community area
- citywide weekly ACF

Main outputs:
- `outputs/tables/global_moran_mean_weekly_density.csv`
- `outputs/tables/local_moran_community_values.csv`
- `outputs/maps/moran_mean_weekly_density_choropleth.png`
- `outputs/maps/local_moran_cluster_map.png`
- `outputs/figures/citywide_weekly_acf.png`

### Step 7. Feature engineering
`06_feature_engineering.R` creates lagged variables and rolling means from the weekly panel for predictive modelling.

Main outputs:
- `data_processed/model_matrix.rds`
- `outputs/tables/model_matrix.csv`
- `outputs/tables/feature_engineering_summary.csv`

### Step 8. Baseline model
`07_model_baseline.R` fits a linear regression baseline model on the training set and evaluates it on the test set.

Main outputs:
- `outputs/tables/baseline_metrics.csv`
- `outputs/tables/baseline_predictions.csv`
- `outputs/figures/baseline_actual_vs_predicted.png`

### Step 9. Random Forest model
`08_model_rf.R` fits a Random Forest model using `ranger`, evaluates it on the same test set, and saves variable importance.

Main outputs:
- `outputs/tables/rf_metrics.csv`
- `outputs/tables/rf_predictions.csv`
- `outputs/tables/rf_variable_importance.csv`
- `outputs/figures/rf_actual_vs_predicted.png`
- `outputs/figures/rf_variable_importance_top15.png`

### Step 10. Model comparison
`09_compare_models.R` compares the baseline and Random Forest results.

Main outputs:
- `outputs/tables/model_comparison_metrics.csv`
- `outputs/figures/model_comparison_metrics.png`

## Main outputs used in the report

### Maps
- `outputs/maps/eda_burglary_bin2d.png`
- `outputs/maps/kde_burglary_contours.png`
- `outputs/maps/moran_mean_weekly_density_choropleth.png`
- `outputs/maps/local_moran_cluster_map.png`

### Figures
- `outputs/figures/citywide_weekly_acf.png`
- `outputs/figures/model_comparison_metrics.png`
- `outputs/figures/rf_variable_importance_top15.png`

### Tables
- `outputs/tables/global_moran_mean_weekly_density.csv`
- `outputs/tables/weekly_panel_summary.csv`
- `outputs/tables/baseline_metrics.csv`
- `outputs/tables/rf_metrics.csv`
- `outputs/tables/model_comparison_metrics.csv`

## Reproducibility notes
- The code assumes that both raw input files are already placed in `data_raw/`.
- The weekly panel excludes incomplete first and last weeks to ensure consistency in temporal aggregation.
- The Random Forest model uses a fixed random seed in the script to improve reproducibility.
- The full workflow can be rerun from `main.R` without manual intervention once the required input files are in place.
