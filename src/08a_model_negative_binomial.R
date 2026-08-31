library(tidyverse)
library(readr)
library(MASS)
library(ggplot2)

source(file.path("src", "utils_metrics.R"))

model_matrix <- readRDS(file.path("data_processed", "model_matrix.rds"))

nb_data <- model_matrix %>%
  dplyr::select(
    community_area, week_start, burglary_count, month,
    lag_1, lag_2, lag_4, lag_8, lag_52,
    rolling_mean_4, rolling_mean_8,
    neighbor_lag_1, neighbor_lag_4
  ) %>%
  filter(complete.cases(.))

train_data <- nb_data %>% filter(week_start < as.Date("2025-01-01"))
test_data <- nb_data %>% filter(week_start >= as.Date("2025-01-01"))
if (nrow(train_data) == 0L || nrow(test_data) == 0L) {
  stop("Negative Binomial training or test set is empty.")
}

nb_model <- MASS::glm.nb(
  burglary_count ~
    lag_1 + lag_2 + lag_4 + lag_8 + lag_52 +
    rolling_mean_4 + rolling_mean_8 +
    neighbor_lag_1 + neighbor_lag_4 +
    factor(month) + factor(community_area),
  data = train_data,
  link = log,
  control = glm.control(maxit = 100)
)

nb_pred <- predict(nb_model, newdata = test_data, type = "response")
nb_predictions <- prediction_frame(test_data, nb_pred, "Negative_Binomial")
nb_metrics <- metric_table(
  nb_predictions$actual,
  nb_predictions$prediction,
  "Negative_Binomial"
)

write_csv(nb_predictions, file.path("outputs", "tables", "nb_predictions.csv"))
write_csv(nb_metrics, file.path("outputs", "tables", "nb_metrics.csv"))
saveRDS(nb_model, file.path("outputs", "models_negative_binomial.rds"))

citywide_compare <- nb_predictions %>%
  group_by(week_start) %>%
  summarise(actual = sum(actual), predicted = sum(prediction), .groups = "drop") %>%
  pivot_longer(c(actual, predicted), names_to = "series", values_to = "count")
p_compare <- ggplot(citywide_compare, aes(week_start, count, color = series)) +
  geom_line(linewidth = 0.8) +
  labs(
    title = "Negative Binomial Model: Actual vs Predicted",
    subtitle = "Count-aware model on the 2025 temporal holdout",
    x = "Week", y = "Citywide count", color = "Series"
  ) +
  theme_minimal()
ggsave(
  file.path("outputs", "figures", "nb_actual_vs_predicted.png"),
  p_compare, width = 10, height = 5, dpi = 300
)

cat("\nNegative Binomial count model complete.\n")
print(nb_metrics)
