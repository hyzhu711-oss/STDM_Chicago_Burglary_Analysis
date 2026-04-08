library(tidyverse)
library(sf)
library(readr)
library(MASS)
library(janitor)
library(ggplot2)

# ========= 1. Read Data =========
crime_clean <- readRDS(file.path("data_processed", "crime_clean.rds"))

# ========= 2. Read Chicago Outer Boundary =========
boundary_path <- file.path("data_raw", "chicago_community_areas.geojson")

if (!file.exists(boundary_path)) {
  stop("Boundary file not found: data_raw/chicago_community_areas.geojson")
}

community_sf <- st_read(boundary_path, quiet = TRUE) %>%
  janitor::clean_names() %>%
  st_transform(4326)

city_outline <- st_union(community_sf) %>%
  st_as_sf()

bbox <- st_bbox(city_outline)

# ========= 3. Remove missing coordinates =========
crime_kde <- crime_clean %>%
  filter(!is.na(longitude), !is.na(latitude))

# ========= 4. Calculate 2D KDE =========
kde_res <- MASS::kde2d(
  x = crime_kde$longitude,
  y = crime_kde$latitude,
  n = 250,
  h = c(0.01, 0.01)
)

# ========= 5. Convert to long format =========
kde_df <- expand.grid(
  longitude = kde_res$x,
  latitude = kde_res$y
) %>%
  mutate(density = as.vector(kde_res$z))

# ========= 6. Generate hotspot threshold table =========
hotspot_summary <- tibble(
  metric = c(
    "max_density",
    "mean_density",
    "p90_density",
    "p95_density",
    "p99_density"
  ),
  value = c(
    max(kde_df$density, na.rm = TRUE),
    mean(kde_df$density, na.rm = TRUE),
    quantile(kde_df$density, 0.90, na.rm = TRUE),
    quantile(kde_df$density, 0.95, na.rm = TRUE),
    quantile(kde_df$density, 0.99, na.rm = TRUE)
  )
)

write_csv(
  hotspot_summary,
  file.path("outputs", "tables", "kde_hotspot_summary.csv")
)

# ========= 7. Extract top hotspot grid cells (top 1%) =========
p99_cut <- quantile(kde_df$density, 0.99, na.rm = TRUE)

top_hotspots <- kde_df %>%
  filter(density >= p99_cut) %>%
  arrange(desc(density))

write_csv(
  top_hotspots,
  file.path("outputs", "tables", "kde_top1pct_cells.csv")
)

# ========= 8. KDE Heatmap (with Chicago Outer Boundary) =========
p_kde <- ggplot() +
  geom_raster(
    data = kde_df,
    aes(x = longitude, y = latitude, fill = density)
  ) +
  geom_sf(
    data = city_outline,
    fill = NA,
    color = "white",
    linewidth = 0.35,
    inherit.aes = FALSE
  ) +
  coord_sf(
    xlim = c(bbox["xmin"], bbox["xmax"]),
    ylim = c(bbox["ymin"], bbox["ymax"]),
    expand = FALSE
  ) +
  scale_fill_viridis_c(option = "C") +
  labs(
    title = "Kernel Density Estimation of Burglary Incidents",
    x = "Longitude",
    y = "Latitude",
    fill = "Density"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "maps", "kde_burglary_density.png"),
  plot = p_kde, width = 8, height = 8, dpi = 300
)

# ========= 9. KDE Hotspots with Contours (with Chicago Outer Boundary) =========
p_kde_contour <- ggplot(kde_df, aes(x = longitude, y = latitude, z = density)) +
  geom_raster(aes(fill = density)) +
  geom_contour(color = "white", bins = 8, linewidth = 0.25) +
  geom_sf(
    data = city_outline,
    fill = NA,
    color = "white",
    linewidth = 0.35,
    inherit.aes = FALSE
  ) +
  coord_sf(
    xlim = c(bbox["xmin"], bbox["xmax"]),
    ylim = c(bbox["ymin"], bbox["ymax"]),
    expand = FALSE
  ) +
  scale_fill_viridis_c(option = "C") +
  labs(
    title = "Burglary Hotspots with KDE Contours",
    x = "Longitude",
    y = "Latitude",
    fill = "Density"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "maps", "kde_burglary_contours.png"),
  plot = p_kde_contour, width = 8, height = 8, dpi = 300
)

# ========= 10. Top Hotspot Cells Scatter Plot (with Chicago Outer Boundary) =========
p_hotspot_cells <- ggplot() +
  geom_raster(
    data = kde_df,
    aes(x = longitude, y = latitude, fill = density),
    alpha = 0.85
  ) +
  geom_point(
    data = top_hotspots,
    aes(x = longitude, y = latitude),
    color = "red",
    size = 0.4,
    alpha = 0.6
  ) +
  geom_sf(
    data = city_outline,
    fill = NA,
    color = "white",
    linewidth = 0.35,
    inherit.aes = FALSE
  ) +
  coord_sf(
    xlim = c(bbox["xmin"], bbox["xmax"]),
    ylim = c(bbox["ymin"], bbox["ymax"]),
    expand = FALSE
  ) +
  scale_fill_viridis_c(option = "C") +
  labs(
    title = "Top 1% KDE Hotspot Cells",
    x = "Longitude",
    y = "Latitude",
    fill = "Density"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "maps", "kde_top1pct_hotspots.png"),
  plot = p_hotspot_cells, width = 8, height = 8, dpi = 300
)

cat("\nKDE hotspot analysis complete.\n")
cat("Newly saved files:\n")
cat("- outputs/tables/kde_hotspot_summary.csv\n")
cat("- outputs/tables/kde_top1pct_cells.csv\n")
cat("- outputs/maps/kde_burglary_density.png\n")
cat("- outputs/maps/kde_burglary_contours.png\n")
cat("- outputs/maps/kde_top1pct_hotspots.png\n")