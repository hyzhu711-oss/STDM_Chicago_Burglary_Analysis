library(tidyverse)
library(readr)
library(ggplot2)

model_compare <- bind_rows(
  read_csv(file.path("outputs", "tables", "baseline_metrics.csv"), show_col_types = FALSE),
  read_csv(file.path("outputs", "tables", "nb_metrics.csv"), show_col_types = FALSE),
  read_csv(file.path("outputs", "tables", "rf_metrics.csv"), show_col_types = FALSE)
)

seasonal_reference <- model_compare %>%
  filter(model == "Seasonal_Naive") %>%
  dplyr::select(metric, seasonal_naive_value = value)

model_compare <- model_compare %>%
  left_join(seasonal_reference, by = "metric") %>%
  mutate(
    improvement_vs_seasonal_naive_pct =
      100 * (seasonal_naive_value - value) / seasonal_naive_value
  )

write_csv(model_compare, file.path("outputs", "tables", "model_comparison_metrics.csv"))

p_compare <- ggplot(model_compare, aes(x = model, y = value, fill = model)) +
  geom_col(show.legend = FALSE) +
  facet_wrap(~ metric, scales = "free_x") +
  coord_flip() +
  labs(
    title = "Final Model Comparison on the 2025 Temporal Holdout",
    subtitle = "All models are evaluated on the same community-week observations",
    x = NULL,
    y = "Metric value (lower is better)"
  ) +
  theme_minimal()
ggsave(
  file.path("outputs", "figures", "model_comparison_metrics.png"),
  p_compare, width = 12, height = 8, dpi = 300
)

cat("\nFinal 2025 model comparison complete.\n")
print(model_compare)
