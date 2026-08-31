library(tidyverse)
library(readr)
library(ggplot2)
library(ranger)

source(file.path("src", "utils_metrics.R"))

model_matrix <- readRDS(file.path("data_processed", "model_matrix.rds"))

rf_data <- model_matrix %>%
  dplyr::select(
    community_area, week_start, burglary_count,
    month, week_of_year,
    lag_1, lag_2, lag_3, lag_4, lag_8, lag_12, lag_26, lag_52,
    rolling_mean_4, rolling_mean_8,
    neighbor_lag_1, neighbor_lag_4
  ) %>%
  filter(complete.cases(.)) %>%
  mutate(
    community_area = as.factor(community_area),
    month = as.factor(month),
    week_of_year = as.factor(week_of_year)
  )

train_data <- rf_data %>% filter(week_start < as.Date("2025-01-01"))
test_data <- rf_data %>% filter(week_start >= as.Date("2025-01-01"))
if (nrow(train_data) == 0L || nrow(test_data) == 0L) {
  stop("Random Forest training or test set is empty.")
}

rf_model <- ranger(
  burglary_count ~ . - week_start,
  data = train_data,
  num.trees = 500,
  mtry = 6,
  min.node.size = 10,
  importance = "permutation",
  seed = 42,
  num.threads = 1
)

rf_pred <- predict(rf_model, data = test_data)$predictions
rf_predictions <- prediction_frame(test_data, rf_pred, "Random_Forest")
rf_metrics <- metric_table(
  rf_predictions$actual,
  rf_predictions$prediction,
  "Random_Forest"
)

rf_importance <- tibble(
  feature = names(rf_model$variable.importance),
  importance = as.numeric(rf_model$variable.importance)
) %>%
  arrange(desc(importance))

write_csv(rf_predictions, file.path("outputs", "tables", "rf_predictions.csv"))
write_csv(rf_metrics, file.path("outputs", "tables", "rf_metrics.csv"))
write_csv(rf_importance, file.path("outputs", "tables", "rf_variable_importance.csv"))
saveRDS(rf_model, file.path("outputs", "models_rf_ranger.rds"))

p_importance <- rf_importance %>%
  slice_head(n = 15) %>%
  mutate(feature = factor(feature, levels = rev(feature))) %>%
  ggplot(aes(x = feature, y = importance)) +
  geom_col(fill = "#2c7fb8") +
  coord_flip() +
  labs(
    title = "Random Forest Permutation Importance",
    subtitle = "Importance is measured by out-of-bag prediction degradation",
    x = NULL,
    y = "Permutation importance"
  ) +
  theme_minimal()
ggsave(
  file.path("outputs", "figures", "rf_variable_importance_top15.png"),
  p_importance, width = 8, height = 6, dpi = 300
)

citywide_compare <- rf_predictions %>%
  group_by(week_start) %>%
  summarise(actual = sum(actual), predicted = sum(prediction), .groups = "drop") %>%
  pivot_longer(c(actual, predicted), names_to = "series", values_to = "count")
p_compare <- ggplot(citywide_compare, aes(week_start, count, color = series)) +
  geom_line(linewidth = 0.8) +
  labs(
    title = "Random Forest: Actual vs Predicted Weekly Burglary Counts",
    subtitle = "2025 temporal holdout",
    x = "Week", y = "Citywide count", color = "Series"
  ) +
  theme_minimal()
ggsave(
  file.path("outputs", "figures", "rf_actual_vs_predicted.png"),
  p_compare, width = 10, height = 5, dpi = 300
)

cat("\nSpatially enriched Random Forest complete.\n")
print(rf_metrics)
