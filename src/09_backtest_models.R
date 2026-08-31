library(tidyverse)
library(MASS)
library(ranger)
library(readr)
library(ggplot2)

source(file.path("src", "utils_metrics.R"))

model_data <- readRDS(file.path("data_processed", "model_matrix.rds")) %>%
  dplyr::select(
    community_area, week_start, burglary_count, month, week_of_year,
    lag_1, lag_2, lag_3, lag_4, lag_8, lag_12, lag_26, lag_52,
    rolling_mean_4, rolling_mean_8,
    neighbor_lag_1, neighbor_lag_4
  ) %>%
  filter(complete.cases(.))

folds <- tribble(
  ~fold, ~train_end, ~test_start, ~test_end,
  "2023_Q1", as.Date("2022-12-26"), as.Date("2023-01-02"), as.Date("2023-03-27"),
  "2023_Q3", as.Date("2023-06-26"), as.Date("2023-07-03"), as.Date("2023-09-25"),
  "2024_Q1", as.Date("2023-12-25"), as.Date("2024-01-01"), as.Date("2024-03-25"),
  "2024_Q3", as.Date("2024-06-24"), as.Date("2024-07-01"), as.Date("2024-09-23")
)

run_fold <- function(fold_name, train_end, test_start, test_end) {
  train <- model_data %>% filter(week_start <= train_end)
  test <- model_data %>% filter(week_start >= test_start, week_start <= test_end)
  if (nrow(train) == 0L || nrow(test) == 0L) {
    stop("Empty backtest split: ", fold_name)
  }

  linear_model <- lm(
    burglary_count ~
      lag_1 + lag_2 + lag_4 + lag_8 + lag_52 +
      rolling_mean_4 + rolling_mean_8 +
      neighbor_lag_1 + neighbor_lag_4 +
      factor(month) + factor(community_area),
    data = train
  )

  nb_model <- MASS::glm.nb(
    burglary_count ~
      lag_1 + lag_2 + lag_4 + lag_8 + lag_52 +
      rolling_mean_4 + rolling_mean_8 +
      neighbor_lag_1 + neighbor_lag_4 +
      factor(month) + factor(community_area),
    data = train,
    link = log,
    control = glm.control(maxit = 100)
  )

  factor_levels <- list(
    community_area = sort(unique(model_data$community_area)),
    month = sort(unique(model_data$month)),
    week_of_year = sort(unique(model_data$week_of_year))
  )
  prepare_rf <- function(x) {
    x %>% mutate(
      community_area = factor(community_area, levels = factor_levels$community_area),
      month = factor(month, levels = factor_levels$month),
      week_of_year = factor(week_of_year, levels = factor_levels$week_of_year)
    )
  }
  train_rf <- prepare_rf(train)
  test_rf <- prepare_rf(test)
  rf_model <- ranger(
    burglary_count ~ . - week_start,
    data = train_rf,
    num.trees = 300,
    mtry = 6,
    min.node.size = 10,
    seed = 42,
    num.threads = 1
  )

  predictions <- list(
    Naive_Last_Week = test$lag_1,
    Seasonal_Naive = test$lag_52,
    Linear_Spatiotemporal = predict(linear_model, newdata = test),
    Negative_Binomial = predict(nb_model, newdata = test, type = "response"),
    Random_Forest = predict(rf_model, data = test_rf)$predictions
  )

  imap_dfr(predictions, function(prediction, model_name) {
    metric_table(test$burglary_count, prediction, model_name) %>%
      mutate(
        fold = fold_name,
        train_end = train_end,
        test_start = test_start,
        test_end = test_end,
        n_test_rows = nrow(test),
        .before = 1
      )
  })
}

backtest_metrics <- pmap_dfr(folds, run_fold)

backtest_summary <- backtest_metrics %>%
  group_by(model, metric) %>%
  summarise(
    mean_value = mean(value),
    sd_value = sd(value),
    n_folds = n(),
    se = sd_value / sqrt(n_folds),
    ci_low = mean_value - qt(0.975, df = n_folds - 1) * se,
    ci_high = mean_value + qt(0.975, df = n_folds - 1) * se,
    .groups = "drop"
  )

write_csv(backtest_metrics, file.path("outputs", "tables", "rolling_backtest_metrics.csv"))
write_csv(backtest_summary, file.path("outputs", "tables", "rolling_backtest_summary.csv"))

p_backtest <- backtest_summary %>%
  filter(metric %in% c("RMSE", "MAE", "Poisson_Deviance")) %>%
  ggplot(aes(x = reorder(model, mean_value), y = mean_value, fill = model)) +
  geom_col(show.legend = FALSE) +
  geom_errorbar(aes(ymin = pmax(ci_low, 0), ymax = ci_high), width = 0.15) +
  coord_flip() +
  facet_wrap(~ metric, scales = "free_x") +
  labs(
    title = "Rolling-Origin Backtest Across Four Independent Quarters",
    subtitle = "Bars show mean performance; error bars show 95% t intervals",
    x = NULL,
    y = "Metric value (lower is better)"
  ) +
  theme_minimal()
ggsave(
  file.path("outputs", "figures", "rolling_backtest_model_comparison.png"),
  p_backtest, width = 12, height = 7, dpi = 300
)

cat("\nRolling-origin model backtest complete.\n")
print(backtest_summary)
