library(dplyr)
library(readr)

message("Running project integrity checks...")

panel <- readRDS(file.path("data_processed", "burglary_weekly_panel.rds"))
model_matrix <- readRDS(file.path("data_processed", "model_matrix.rds"))

stopifnot(
  nrow(panel) == n_distinct(panel$community_area) * n_distinct(panel$week_start),
  !anyDuplicated(panel[c("community_area", "week_start")]),
  all(panel$burglary_count >= 0),
  n_distinct(panel$community_area) == 77L
)

lag_check <- model_matrix %>%
  arrange(community_area, week_start) %>%
  group_by(community_area) %>%
  mutate(expected_lag_1 = dplyr::lag(burglary_count)) %>%
  ungroup() %>%
  filter(!is.na(expected_lag_1))
stopifnot(isTRUE(all.equal(lag_check$lag_1, lag_check$expected_lag_1)))

spatial_features <- model_matrix %>%
  filter(!is.na(lag_52)) %>%
  dplyr::select(neighbor_lag_1, neighbor_lag_4)
stopifnot(all(is.finite(as.matrix(spatial_features))))

prediction_files <- c(
  "baseline_predictions.csv",
  "nb_predictions.csv",
  "rf_predictions.csv"
)
predictions <- lapply(prediction_files, function(filename) {
  readr::read_csv(
    file.path("outputs", "tables", filename),
    show_col_types = FALSE
  )
})
stopifnot(
  all(vapply(predictions, function(x) all(x$prediction >= 0), logical(1))),
  length(unique(vapply(predictions, nrow, integer(1)))) <= 2L
)

hotspot_validation <- readr::read_csv(
  file.path("outputs", "tables", "prospective_hotspot_validation.csv"),
  show_col_types = FALSE
)
stopifnot(
  all(hotspot_validation$predictive_accuracy_index > 1),
  all(hotspot_validation$hit_rate > hotspot_validation$actual_area_share)
)

local_moran <- readr::read_csv(
  file.path("outputs", "tables", "local_moran_community_values.csv"),
  show_col_types = FALSE
)
stopifnot(all(local_moran$local_p_fdr >= local_moran$local_p_permutation))

message("All project integrity checks passed.")
