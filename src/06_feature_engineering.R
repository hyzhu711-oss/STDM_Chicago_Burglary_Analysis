library(tidyverse)
library(lubridate)
library(readr)
library(sf)
library(spdep)
library(janitor)

source(file.path("src", "utils_spatial.R"))

weekly_panel <- readRDS(file.path("data_processed", "burglary_weekly_panel.rds"))

# A compact trailing mean helper avoids introducing another runtime dependency.
slider_mean <- function(x, window) {
  stats::filter(x, rep(1 / window, window), sides = 1) %>% as.numeric()
}

# Recreate rolling means after defining the helper. The explicit lag ensures that
# the target week is never included in its own predictors.
model_matrix <- weekly_panel %>%
  arrange(community_area, week_start) %>%
  group_by(community_area) %>%
  mutate(
    lag_1  = lag(burglary_count, 1),
    lag_2  = lag(burglary_count, 2),
    lag_3  = lag(burglary_count, 3),
    lag_4  = lag(burglary_count, 4),
    lag_8  = lag(burglary_count, 8),
    lag_12 = lag(burglary_count, 12),
    lag_26 = lag(burglary_count, 26),
    lag_52 = lag(burglary_count, 52),
    rolling_mean_4 = slider_mean(lag(burglary_count, 1), 4),
    rolling_mean_8 = slider_mean(lag(burglary_count, 1), 8)
  ) %>%
  ungroup() %>%
  mutate(
    month = as.integer(month),
    week_of_year = as.integer(week_of_year),
    year = as.integer(year),
    trend_index = as.integer(difftime(week_start, min(week_start), units = "weeks"))
  )

community_sf <- st_read(
  file.path("data_raw", "chicago_community_areas.geojson"),
  quiet = TRUE
) %>%
  clean_names() %>%
  st_make_valid()
id_col <- identify_community_id(community_sf)
community_sf <- community_sf %>%
  mutate(community_area = as.integer(.data[[id_col]])) %>%
  filter(!is.na(community_area))

missing_areas <- setdiff(unique(model_matrix$community_area), community_sf$community_area)
if (length(missing_areas) > 0L) {
  stop("Community areas missing from boundary data: ", paste(missing_areas, collapse = ", "))
}

neighbors <- poly2nb(community_sf, queen = TRUE)
weights <- listw2mat(nb2listw(neighbors, style = "W", zero.policy = TRUE))
area_order <- community_sf$community_area

make_neighbor_feature <- function(data, value_col, feature_name) {
  wide <- data %>%
    dplyr::select(week_start, community_area, all_of(value_col)) %>%
    pivot_wider(names_from = community_area, values_from = all_of(value_col)) %>%
    arrange(week_start)

  lag_matrix <- as.matrix(wide[, as.character(area_order), drop = FALSE])
  neighbor_matrix <- lag_matrix %*% t(weights)
  neighbor_wide <- as_tibble(neighbor_matrix)
  names(neighbor_wide) <- as.character(area_order)

  bind_cols(tibble(week_start = wide$week_start), neighbor_wide) %>%
    pivot_longer(
      cols = -week_start,
      names_to = "community_area",
      values_to = feature_name
    ) %>%
    mutate(community_area = as.integer(community_area))
}

neighbor_lag_1 <- make_neighbor_feature(model_matrix, "lag_1", "neighbor_lag_1")
neighbor_lag_4 <- make_neighbor_feature(model_matrix, "lag_4", "neighbor_lag_4")

model_matrix <- model_matrix %>%
  left_join(neighbor_lag_1, by = c("community_area", "week_start")) %>%
  left_join(neighbor_lag_4, by = c("community_area", "week_start")) %>%
  arrange(community_area, week_start)

feature_summary <- tibble(
  metric = c(
    "n_rows",
    "n_community_areas",
    "n_weeks",
    "complete_for_linear_model",
    "complete_for_spatiotemporal_model"
  ),
  value = c(
    nrow(model_matrix),
    n_distinct(model_matrix$community_area),
    n_distinct(model_matrix$week_start),
    sum(complete.cases(model_matrix %>% dplyr::select(
      burglary_count, lag_1, lag_2, lag_4, lag_8,
      rolling_mean_4, rolling_mean_8
    ))),
    sum(complete.cases(model_matrix %>% dplyr::select(
      burglary_count, lag_1, lag_4, lag_52,
      rolling_mean_4, rolling_mean_8,
      neighbor_lag_1, neighbor_lag_4
    )))
  )
)

saveRDS(model_matrix, file.path("data_processed", "model_matrix.rds"))
write_csv(model_matrix, file.path("outputs", "tables", "model_matrix.csv"))
write_csv(feature_summary, file.path("outputs", "tables", "feature_engineering_summary.csv"))

cat("\nLeakage-safe temporal and spatial-neighbor features complete.\n")
print(feature_summary)
