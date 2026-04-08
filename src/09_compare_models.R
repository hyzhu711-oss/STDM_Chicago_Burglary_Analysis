library(tidyverse)
library(readr)
library(ggplot2)

baseline_metrics <- read_csv(
  file.path("outputs", "tables", "baseline_metrics.csv"),
  show_col_types = FALSE
) %>%
  mutate(model = "Baseline_LM")

rf_metrics <- read_csv(
  file.path("outputs", "tables", "rf_metrics.csv"),
  show_col_types = FALSE
) %>%
  mutate(model = "Random_Forest")

model_compare <- bind_rows(baseline_metrics, rf_metrics) %>%
  dplyr::select(model, metric, value)

write_csv(
  model_compare,
  file.path("outputs", "tables", "model_comparison_metrics.csv")
)

p_compare <- ggplot(model_compare, aes(x = model, y = value, fill = model)) +
  geom_col() +
  facet_wrap(~ metric, scales = "free_y") +
  labs(
    title = "Model Comparison: Baseline vs Random Forest",
    x = "Model",
    y = "Metric Value"
  ) +
  theme_minimal() +
  theme(legend.position = "none")

ggsave(
  filename = file.path("outputs", "figures", "model_comparison_metrics.png"),
  plot = p_compare, width = 10, height = 5, dpi = 300
)

cat("\nModel comparison complete.\n")
cat("Newly saved files:\n")
cat("- outputs/tables/model_comparison_metrics.csv\n")
cat("- outputs/figures/model_comparison_metrics.png\n")