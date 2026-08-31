poisson_deviance <- function(actual, predicted) {
  predicted <- pmax(as.numeric(predicted), 1e-6)
  actual <- as.numeric(actual)
  terms <- ifelse(
    actual == 0,
    predicted,
    actual * log(actual / predicted) - (actual - predicted)
  )
  2 * mean(terms)
}

metric_table <- function(actual, predicted, model) {
  actual <- as.numeric(actual)
  predicted <- pmax(as.numeric(predicted), 0)
  denominator <- abs(actual) + abs(predicted)
  smape_terms <- ifelse(denominator == 0, 0, 2 * abs(predicted - actual) / denominator)

  tibble::tibble(
    model = model,
    metric = c("RMSE", "MAE", "sMAPE", "Poisson_Deviance"),
    value = c(
      sqrt(mean((predicted - actual)^2)),
      mean(abs(predicted - actual)),
      mean(smape_terms),
      poisson_deviance(actual, predicted)
    )
  )
}

prediction_frame <- function(test_data, predicted, model) {
  test_data %>%
    dplyr::transmute(
      community_area,
      week_start,
      actual = burglary_count,
      model = model,
      prediction = pmax(as.numeric(predicted), 0),
      residual = actual - prediction,
      abs_error = abs(residual),
      sq_error = residual^2
    )
}
