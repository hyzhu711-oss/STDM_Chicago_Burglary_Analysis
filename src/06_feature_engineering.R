library(tidyverse)
library(lubridate)
library(readr)

# ========= 1. Read weekly panel =========
weekly_panel <- readRDS(file.path("data_processed", "burglary_weekly_panel.rds"))

# ========= 2. Generate lagged features by community_area =========
model_matrix <- weekly_panel %>%
  arrange(community_area, week_start) %>%
  group_by(community_area) %>%
  mutate(
    lag_1  = lag(burglary_count, 1),
    lag_2  = lag(burglary_count, 2),
    lag_3  = lag(burglary_count, 3),
    lag_4  = lag(burglary_count, 4),
    lag_8  = lag(burglary_count, 8),
    lag_12 = lag(burglary_count, 12),
    lag_26 = lag(burglary_count, 26),
    lag_52 = lag(burglary_count, 52),
    
    rolling_mean_4 = if_else(
      !is.na(lag_1) & !is.na(lag_2) & !is.na(lag_3) & !is.na(lag_4),
      (lag_1 + lag_2 + lag_3 + lag_4) / 4,
      NA_real_
    ),
    
    rolling_mean_8 = if_else(
      !is.na(lag_1) & !is.na(lag_2) & !is.na(lag_3) & !is.na(lag_4) &
        !is.na(lag(burglary_count, 5)) & !is.na(lag(burglary_count, 6)) &
        !is.na(lag(burglary_count, 7)) & !is.na(lag(burglary_count, 8)),
      (
        lag_1 + lag_2 + lag_3 + lag_4 +
          lag(burglary_count, 5) + lag(burglary_count, 6) +
          lag(burglary_count, 7) + lag(burglary_count, 8)
      ) / 8,
      NA_real_
    )
  ) %>%
  ungroup() %>%
  mutate(
    month = as.integer(month),
    week_of_year = as.integer(week_of_year),
    year = as.integer(year)
  )

# ========= 3. Complete feature availability summary =========
feature_summary <- tibble(
  metric = c(
    "n_rows",
    "n_community_areas",
    "n_weeks",
    "complete_for_baseline_model"
  ),
  value = c(
    nrow(model_matrix),
    n_distinct(model_matrix$community_area),
    n_distinct(model_matrix$week_start),
    sum(
      complete.cases(
        model_matrix %>%
          dplyr::select(
            burglary_count, lag_1, lag_2, lag_4, lag_8,
            rolling_mean_4, rolling_mean_8
          )
      )
    )
  )
)

print(feature_summary)

# ========= 4. Save =========
saveRDS(model_matrix, file.path("data_processed", "model_matrix.rds"))

write_csv(
  model_matrix,
  file.path("outputs", "tables", "model_matrix.csv")
)

write_csv(
  feature_summary,
  file.path("outputs", "tables", "feature_engineering_summary.csv")
)

cat("\nFeature engineering complete.\n")
cat("Newly saved files:\n")
cat("- data_processed/model_matrix.rds\n")
cat("- outputs/tables/model_matrix.csv\n")
cat("- outputs/tables/feature_engineering_summary.csv\n")