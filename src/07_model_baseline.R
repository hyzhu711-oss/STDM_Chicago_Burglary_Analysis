library(tidyverse)
library(readr)
library(ggplot2)

# ========= 1. Read feature matrix =========
model_matrix <- readRDS(file.path("data_processed", "model_matrix.rds"))

# ========= 2. Select required fields for baseline model =========
baseline_data <- model_matrix %>%
  dplyr::select(
    community_area,
    week_start,
    burglary_count,
    year,
    month,
    week_of_year,
    lag_1,
    lag_2,
    lag_4,
    lag_8,
    rolling_mean_4,
    rolling_mean_8
  ) %>%
  filter(
    complete.cases(.)
  )

# ========= 3. Split train/test sets by time =========
train_data <- baseline_data %>%
  filter(week_start < as.Date("2025-01-01"))

test_data <- baseline_data %>%
  filter(week_start >= as.Date("2025-01-01"))

cat("Training set rows: ", nrow(train_data), "\n")
cat("Test set rows: ", nrow(test_data), "\n")

if (nrow(train_data) == 0 | nrow(test_data) == 0) {
  stop("Training or test set is empty, please check the time split.")
}

# ========= 4. Baseline model =========
# Build a reliable baseline using linear regression first
baseline_model <- lm(
  burglary_count ~
    lag_1 + lag_2 + lag_4 + lag_8 +
    rolling_mean_4 + rolling_mean_8 +
    factor(month) + factor(community_area),
  data = train_data
)

# ========= 5. Prediction =========
test_pred <- predict(baseline_model, newdata = test_data)
test_pred <- pmax(test_pred, 0)

baseline_predictions <- test_data %>%
  mutate(
    pred_baseline = test_pred,
    abs_error = abs(pred_baseline - burglary_count),
    sq_error = (pred_baseline - burglary_count)^2,
    smape = if_else(
      burglary_count == 0 & pred_baseline == 0,
      0,
      2 * abs(pred_baseline - burglary_count) / (abs(burglary_count) + abs(pred_baseline))
    )
  )

# ========= 6. Evaluation metrics =========
baseline_metrics <- tibble(
  metric = c("RMSE", "MAE", "sMAPE"),
  value = c(
    sqrt(mean(baseline_predictions$sq_error)),
    mean(baseline_predictions$abs_error),
    mean(baseline_predictions$smape, na.rm = TRUE)
  )
)

print(baseline_metrics)

# ========= 7. Aggregate to citywide weekly level for plotting =========
citywide_compare <- baseline_predictions %>%
  group_by(week_start) %>%
  summarise(
    actual = sum(burglary_count),
    predicted = sum(pred_baseline),
    .groups = "drop"
  ) %>%
  pivot_longer(
    cols = c(actual, predicted),
    names_to = "series",
    values_to = "count"
  )

p_city_compare <- ggplot(citywide_compare, aes(x = week_start, y = count, color = series)) +
  geom_line(linewidth = 0.8) +
  labs(
    title = "Baseline Model: Actual vs Predicted Weekly Burglary Counts",
    x = "Week",
    y = "Count",
    color = "Series"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "figures", "baseline_actual_vs_predicted.png"),
  plot = p_city_compare, width = 10, height = 5, dpi = 300
)

# ========= 8. Community areas with highest errors =========
community_error_summary <- baseline_predictions %>%
  group_by(community_area) %>%
  summarise(
    mae = mean(abs_error),
    rmse = sqrt(mean(sq_error)),
    .groups = "drop"
  ) %>%
  arrange(desc(mae))

write_csv(
  community_error_summary,
  file.path("outputs", "tables", "baseline_community_error_summary.csv")
)

# ========= 9. Save =========
write_csv(
  baseline_predictions,
  file.path("outputs", "tables", "baseline_predictions.csv")
)

write_csv(
  baseline_metrics,
  file.path("outputs", "tables", "baseline_metrics.csv")
)

saveRDS(
  baseline_model,
  file.path("outputs", "models_baseline_lm.rds")
)

cat("\nBaseline model complete.\n")
cat("Newly saved files:\n")
cat("- outputs/tables/baseline_predictions.csv\n")
cat("- outputs/tables/baseline_metrics.csv\n")
cat("- outputs/tables/baseline_community_error_summary.csv\n")
cat("- outputs/figures/baseline_actual_vs_predicted.png\n")
cat("- outputs/models_baseline_lm.rds\n")