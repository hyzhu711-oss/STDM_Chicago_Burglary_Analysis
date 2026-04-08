library(tidyverse)
library(readr)
library(ggplot2)
library(ranger)

# ========= 1. Read feature matrix =========
model_matrix <- readRDS(file.path("data_processed", "model_matrix.rds"))

# ========= 2. Select fields for Random Forest =========
rf_data <- model_matrix %>%
  dplyr::select(
    community_area,
    week_start,
    burglary_count,
    year,
    month,
    week_of_year,
    lag_1,
    lag_2,
    lag_3,
    lag_4,
    lag_8,
    lag_12,
    lag_26,
    lag_52,
    rolling_mean_4,
    rolling_mean_8
  ) %>%
  filter(
    complete.cases(.)
  ) %>%
  mutate(
    community_area = as.factor(community_area),
    month = as.factor(month),
    week_of_year = as.factor(week_of_year)
  )

# ========= 3. Split train/test sets by time =========
train_data <- rf_data %>%
  filter(week_start < as.Date("2025-01-01"))

test_data <- rf_data %>%
  filter(week_start >= as.Date("2025-01-01"))

cat("RF training set rows: ", nrow(train_data), "\n")
cat("RF test set rows: ", nrow(test_data), "\n")

if (nrow(train_data) == 0 | nrow(test_data) == 0) {
  stop("Random Forest training or test set is empty, please check the time split.")
}

# ========= 4. Train Random Forest =========
rf_model <- ranger(
  burglary_count ~ . - week_start,
  data = train_data,
  num.trees = 500,
  mtry = 5,
  min.node.size = 10,
  importance = "impurity",
  seed = 42
)

# ========= 5. Prediction =========
rf_pred <- predict(rf_model, data = test_data)$predictions
rf_pred <- pmax(rf_pred, 0)

rf_predictions <- test_data %>%
  mutate(
    pred_rf = rf_pred,
    abs_error = abs(pred_rf - burglary_count),
    sq_error = (pred_rf - burglary_count)^2,
    smape = if_else(
      burglary_count == 0 & pred_rf == 0,
      0,
      2 * abs(pred_rf - burglary_count) / (abs(burglary_count) + abs(pred_rf))
    )
  )

# ========= 6. Evaluation metrics =========
rf_metrics <- tibble(
  metric = c("RMSE", "MAE", "sMAPE"),
  value = c(
    sqrt(mean(rf_predictions$sq_error)),
    mean(rf_predictions$abs_error),
    mean(rf_predictions$smape, na.rm = TRUE)
  )
)

print(rf_metrics)

# ========= 7. Feature importance =========
rf_importance <- tibble(
  feature = names(rf_model$variable.importance),
  importance = as.numeric(rf_model$variable.importance)
) %>%
  arrange(desc(importance))

write_csv(
  rf_importance,
  file.path("outputs", "tables", "rf_variable_importance.csv")
)

p_importance <- ggplot(
  rf_importance %>% slice_head(n = 15) %>%
    mutate(feature = factor(feature, levels = rev(feature))),
  aes(x = feature, y = importance)
) +
  geom_col() +
  coord_flip() +
  labs(
    title = "Top 15 Variable Importances in Random Forest",
    x = "Feature",
    y = "Importance"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "figures", "rf_variable_importance_top15.png"),
  plot = p_importance, width = 8, height = 6, dpi = 300
)

# ========= 8. Aggregate to citywide weekly level for plotting =========
citywide_compare_rf <- rf_predictions %>%
  group_by(week_start) %>%
  summarise(
    actual = sum(burglary_count),
    predicted = sum(pred_rf),
    .groups = "drop"
  ) %>%
  pivot_longer(
    cols = c(actual, predicted),
    names_to = "series",
    values_to = "count"
  )

p_city_compare_rf <- ggplot(citywide_compare_rf, aes(x = week_start, y = count, color = series)) +
  geom_line(linewidth = 0.8) +
  labs(
    title = "Random Forest: Actual vs Predicted Weekly Burglary Counts",
    x = "Week",
    y = "Count",
    color = "Series"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "figures", "rf_actual_vs_predicted.png"),
  plot = p_city_compare_rf, width = 10, height = 5, dpi = 300
)

# ========= 9. Save =========
write_csv(
  rf_predictions,
  file.path("outputs", "tables", "rf_predictions.csv")
)

write_csv(
  rf_metrics,
  file.path("outputs", "tables", "rf_metrics.csv")
)

saveRDS(
  rf_model,
  file.path("outputs", "models_rf_ranger.rds")
)

cat("\nRandom Forest model complete.\n")
cat("Newly saved files:\n")
cat("- outputs/tables/rf_predictions.csv\n")
cat("- outputs/tables/rf_metrics.csv\n")
cat("- outputs/tables/rf_variable_importance.csv\n")
cat("- outputs/figures/rf_actual_vs_predicted.png\n")
cat("- outputs/figures/rf_variable_importance_top15.png\n")
cat("- outputs/models_rf_ranger.rds\n")