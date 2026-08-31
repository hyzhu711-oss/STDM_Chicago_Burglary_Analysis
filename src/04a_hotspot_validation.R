library(tidyverse)
library(sf)
library(readr)
library(MASS)
library(janitor)
library(ggplot2)

source(file.path("src", "utils_spatial.R"))

analysis_crs <- 26916
training_end <- as.POSIXct("2025-01-01 00:00:00", tz = "America/Chicago")

crime_clean <- readRDS(file.path("data_processed", "crime_clean.rds"))
crime_sf <- st_as_sf(
  crime_clean,
  coords = c("longitude", "latitude"),
  crs = 4326,
  remove = FALSE
)

community_sf <- st_read(
  file.path("data_raw", "chicago_community_areas.geojson"),
  quiet = TRUE
) %>%
  clean_names() %>%
  st_make_valid() %>%
  st_transform(analysis_crs)
city_outline <- community_sf %>% st_union() %>% st_as_sf()

train_points <- crime_sf %>% filter(date < training_end)
test_points <- crime_sf %>% filter(date >= training_end)
if (nrow(train_points) == 0L || nrow(test_points) == 0L) {
  stop("The prospective hotspot split produced an empty train or test set.")
}

kde_train <- build_masked_kde_grid(
  points_sf = train_points,
  city_polygon = city_outline,
  grid_n = 250L
)
grid_sf <- kde_train$grid %>%
  arrange(desc(intensity_per_km2)) %>%
  mutate(risk_rank = row_number())

test_projected <- st_transform(test_points, analysis_crs)
nearest_grid_index <- st_nearest_feature(test_projected, grid_sf)
test_grid_ids <- grid_sf$grid_id[nearest_grid_index]

coverage_levels <- c(0.01, 0.05, 0.10)
validation_metrics <- map_dfr(coverage_levels, function(target_coverage) {
  n_hot_cells <- ceiling(target_coverage * nrow(grid_sf))
  hotspot_ids <- grid_sf$grid_id[seq_len(n_hot_cells)]
  hit_count <- sum(test_grid_ids %in% hotspot_ids)
  actual_area_share <- n_hot_cells / nrow(grid_sf)
  hit_rate <- hit_count / length(test_grid_ids)

  tibble(
    training_period = "2020-2024",
    test_period = "2025",
    target_area_share = target_coverage,
    actual_area_share = actual_area_share,
    n_hotspot_cells = n_hot_cells,
    test_incidents = length(test_grid_ids),
    incidents_captured = hit_count,
    hit_rate = hit_rate,
    predictive_accuracy_index = hit_rate / actual_area_share
  )
})

write_csv(
  validation_metrics,
  file.path("outputs", "tables", "prospective_hotspot_validation.csv")
)

five_pct_ids <- grid_sf$grid_id[seq_len(ceiling(0.05 * nrow(grid_sf)))]
grid_plot <- grid_sf %>%
  st_drop_geometry() %>%
  mutate(is_top_5pct = grid_id %in% five_pct_ids)
captured_test_points <- test_projected[test_grid_ids %in% five_pct_ids, ]
five_pct_result <- validation_metrics %>%
  filter(target_area_share == 0.05)

p_validation <- ggplot() +
  geom_tile(
    data = grid_plot,
    aes(x = x, y = y, fill = intensity_per_km2),
    width = kde_train$cell_width_m,
    height = kde_train$cell_height_m
  ) +
  geom_tile(
    data = filter(grid_plot, is_top_5pct),
    aes(x = x, y = y),
    width = kde_train$cell_width_m,
    height = kde_train$cell_height_m,
    fill = NA,
    color = "#ff3b30",
    linewidth = 0.15
  ) +
  geom_sf(data = captured_test_points, color = "white", size = 0.15, alpha = 0.25) +
  geom_sf(data = city_outline, fill = NA, color = "white", linewidth = 0.35) +
  scale_fill_viridis_c(option = "C") +
  coord_sf(expand = FALSE) +
  labs(
    title = "Prospective Hotspot Validation",
    subtitle = sprintf(
      "Top 5%% area captured %.1f%% of 2025 incidents (PAI = %.2f)",
      100 * five_pct_result$hit_rate,
      five_pct_result$predictive_accuracy_index
    ),
    x = "Longitude",
    y = "Latitude",
    fill = "Training KDE\nincidents / km2"
  ) +
  theme_minimal()

ggsave(
  file.path("outputs", "maps", "prospective_hotspot_validation_5pct.png"),
  p_validation, width = 8, height = 8, dpi = 300
)

cat("\nProspective hotspot validation complete.\n")
print(validation_metrics)
