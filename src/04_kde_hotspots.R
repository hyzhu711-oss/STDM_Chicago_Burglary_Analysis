library(tidyverse)
library(sf)
library(readr)
library(MASS)
library(janitor)
library(ggplot2)

source(file.path("src", "utils_spatial.R"))

analysis_crs <- 26916

crime_clean <- readRDS(file.path("data_processed", "crime_clean.rds"))
crime_sf <- st_as_sf(
  crime_clean,
  coords = c("longitude", "latitude"),
  crs = 4326,
  remove = FALSE
)

boundary_path <- file.path("data_raw", "chicago_community_areas.geojson")
if (!file.exists(boundary_path)) {
  stop("Boundary file not found: ", boundary_path)
}

community_sf <- st_read(boundary_path, quiet = TRUE) %>%
  clean_names() %>%
  st_make_valid() %>%
  st_transform(analysis_crs)
city_outline <- community_sf %>% st_union() %>% st_as_sf()

kde_result <- build_masked_kde_grid(
  points_sf = crime_sf,
  city_polygon = city_outline,
  grid_n = 250L
)

kde_grid_sf <- kde_result$grid %>%
  mutate(
    hotspot_percentile = percent_rank(intensity_per_km2),
    is_top_1pct = hotspot_percentile >= 0.99
  )
kde_df <- kde_grid_sf %>% st_drop_geometry()
top_hotspots <- kde_df %>%
  filter(is_top_1pct) %>%
  arrange(desc(intensity_per_km2))

hotspot_summary <- tibble(
  metric = c(
    "projected_crs_epsg",
    "n_incidents",
    "grid_cells_inside_city",
    "cell_width_m",
    "cell_height_m",
    "bandwidth_x_m",
    "bandwidth_y_m",
    "max_intensity_per_km2",
    "p95_intensity_per_km2",
    "p99_intensity_per_km2"
  ),
  value = c(
    analysis_crs,
    kde_result$n_points,
    nrow(kde_df),
    kde_result$cell_width_m,
    kde_result$cell_height_m,
    kde_result$bandwidth[1],
    kde_result$bandwidth[2],
    max(kde_df$intensity_per_km2, na.rm = TRUE),
    quantile(kde_df$intensity_per_km2, 0.95, na.rm = TRUE),
    quantile(kde_df$intensity_per_km2, 0.99, na.rm = TRUE)
  )
)

write_csv(hotspot_summary, file.path("outputs", "tables", "kde_hotspot_summary.csv"))
write_csv(top_hotspots, file.path("outputs", "tables", "kde_top1pct_cells.csv"))

cell_width <- kde_result$cell_width_m
cell_height <- kde_result$cell_height_m

p_kde <- ggplot() +
  geom_tile(
    data = kde_df,
    aes(x = x, y = y, fill = intensity_per_km2),
    width = cell_width,
    height = cell_height
  ) +
  geom_sf(data = city_outline, fill = NA, color = "white", linewidth = 0.35) +
  scale_fill_viridis_c(option = "C") +
  coord_sf(expand = FALSE) +
  labs(
    title = "Chicago Burglary KDE in a Metric CRS",
    subtitle = sprintf(
      "Normal-reference bandwidth: %.0f m east-west, %.0f m north-south",
      kde_result$bandwidth[1], kde_result$bandwidth[2]
    ),
    x = "Longitude",
    y = "Latitude",
    fill = "Estimated\nincidents / km2"
  ) +
  theme_minimal()

ggsave(
  file.path("outputs", "maps", "kde_burglary_density.png"),
  p_kde, width = 8, height = 8, dpi = 300
)

p_kde_contour <- ggplot(kde_df, aes(x = x, y = y, z = intensity_per_km2)) +
  geom_tile(
    aes(fill = intensity_per_km2),
    width = cell_width,
    height = cell_height
  ) +
  geom_contour(color = "white", bins = 8, linewidth = 0.25) +
  geom_sf(
    data = city_outline,
    fill = NA,
    color = "white",
    linewidth = 0.35,
    inherit.aes = FALSE
  ) +
  scale_fill_viridis_c(option = "C") +
  coord_sf(expand = FALSE) +
  labs(
    title = "Boundary-Masked Burglary KDE with Contours",
    x = "Longitude",
    y = "Latitude",
    fill = "Estimated\nincidents / km2"
  ) +
  theme_minimal()

ggsave(
  file.path("outputs", "maps", "kde_burglary_contours.png"),
  p_kde_contour, width = 8, height = 8, dpi = 300
)

p_hotspot_cells <- ggplot() +
  geom_tile(
    data = kde_df,
    aes(x = x, y = y, fill = intensity_per_km2),
    width = cell_width,
    height = cell_height
  ) +
  geom_tile(
    data = top_hotspots,
    aes(x = x, y = y),
    width = cell_width,
    height = cell_height,
    fill = NA,
    color = "#ff3b30",
    linewidth = 0.25
  ) +
  geom_sf(data = city_outline, fill = NA, color = "white", linewidth = 0.35) +
  scale_fill_viridis_c(option = "C") +
  coord_sf(expand = FALSE) +
  labs(
    title = "Top 1% Historical Burglary Hotspot Cells",
    subtitle = "KDE cells are restricted to the Chicago boundary",
    x = "Longitude",
    y = "Latitude",
    fill = "Estimated\nincidents / km2"
  ) +
  theme_minimal()

ggsave(
  file.path("outputs", "maps", "kde_top1pct_hotspots.png"),
  p_hotspot_cells, width = 8, height = 8, dpi = 300
)

cat("\nMetric, boundary-masked KDE analysis complete.\n")
cat("Bandwidths (m): ", paste(round(kde_result$bandwidth), collapse = ", "), "\n")
