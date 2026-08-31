library(tidyverse)
library(readr)
library(ggplot2)

source(file.path("src", "utils_metrics.R"))

model_matrix <- readRDS(file.path("data_processed", "model_matrix.rds"))

baseline_data <- model_matrix %>%
  dplyr::select(
    community_area, week_start, burglary_count, month,
    lag_1, lag_2, lag_4, lag_8, lag_52,
    rolling_mean_4, rolling_mean_8,
    neighbor_lag_1, neighbor_lag_4
  ) %>%
  filter(complete.cases(.))

train_data <- baseline_data %>% filter(week_start < as.Date("2025-01-01"))
test_data <- baseline_data %>% filter(week_start >= as.Date("2025-01-01"))
if (nrow(train_data) == 0L || nrow(test_data) == 0L) {
  stop("Training or test set is empty.")
}

linear_model <- lm(
  burglary_count ~
    lag_1 + lag_2 + lag_4 + lag_8 + lag_52 +
    rolling_mean_4 + rolling_mean_8 +
    neighbor_lag_1 + neighbor_lag_4 +
    factor(month) + factor(community_area),
  data = train_data
)

prediction_list <- list(
  prediction_frame(test_data, test_data$lag_1, "Naive_Last_Week"),
  prediction_frame(test_data, test_data$lag_52, "Seasonal_Naive"),
  prediction_frame(
    test_data,
    predict(linear_model, newdata = test_data),
    "Linear_Spatiotemporal"
  )
)
baseline_predictions <- bind_rows(prediction_list)

baseline_metrics <- baseline_predictions %>%
  group_split(model) %>%
  map_dfr(~ metric_table(.x$actual, .x$prediction, unique(.x$model)))

write_csv(baseline_predictions, file.path("outputs", "tables", "baseline_predictions.csv"))
write_csv(baseline_metrics, file.path("outputs", "tables", "baseline_metrics.csv"))
saveRDS(linear_model, file.path("outputs", "models_baseline_lm.rds"))

citywide_compare <- baseline_predictions %>%
  group_by(model, week_start) %>%
  summarise(
    actual = sum(actual),
    predicted = sum(prediction),
    .groups = "drop"
  ) %>%
  pivot_longer(c(actual, predicted), names_to = "series", values_to = "count")

p_city_compare <- ggplot(
  citywide_compare,
  aes(x = week_start, y = count, color = series)
) +
  geom_line(linewidth = 0.7) +
  facet_wrap(~ model, ncol = 1) +
  labs(
    title = "Baseline Models: Actual vs Predicted Weekly Burglary Counts",
    subtitle = "2025 temporal holdout",
    x = "Week",
    y = "Citywide count",
    color = "Series"
  ) +
  theme_minimal()

ggsave(
  file.path("outputs", "figures", "baseline_actual_vs_predicted.png"),
  p_city_compare, width = 10, height = 9, dpi = 300
)

community_error_summary <- baseline_predictions %>%
  group_by(model, community_area) %>%
  summarise(
    mae = mean(abs_error),
    rmse = sqrt(mean(sq_error)),
    .groups = "drop"
  ) %>%
  arrange(model, desc(mae))
write_csv(
  community_error_summary,
  file.path("outputs", "tables", "baseline_community_error_summary.csv")
)

cat("\nNaive and linear baselines complete.\n")
print(baseline_metrics)
