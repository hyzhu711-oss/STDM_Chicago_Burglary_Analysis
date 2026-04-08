library(tidyverse)
library(sf)
library(readr)
library(janitor)
library(ggplot2)

# ========= 1. Read Data =========
crime_clean <- readRDS(file.path("data_processed", "crime_clean.rds"))
crime_sf <- readRDS(file.path("data_processed", "crime_points_sf.rds"))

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

# ========= 3. Basic Checks =========
cat("crime_clean rows: ", nrow(crime_clean), "\n")
cat("crime_sf rows: ", nrow(crime_sf), "\n")

# ========= 4. Point Distribution Map (with Chicago Outer Boundary) =========
p_points <- ggplot() +
  geom_sf(data = city_outline, fill = NA, color = "black", linewidth = 0.4) +
  geom_sf(data = crime_sf, size = 0.15, alpha = 0.08) +
  labs(
    title = "Burglary Point Distribution in Chicago (2020-2025)",
    x = "Longitude",
    y = "Latitude"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "maps", "eda_burglary_points.png"),
  plot = p_points, width = 8, height = 8, dpi = 300
)

# ========= 5. 2D Binned Heatmap (with Chicago Outer Boundary) =========
p_bin2d <- ggplot() +
  geom_bin2d(
    data = crime_clean,
    aes(x = longitude, y = latitude),
    bins = 80
  ) +
  scale_fill_viridis_c(option = "C") +
  geom_sf(
    data = city_outline,
    fill = NA,
    color = "black",
    linewidth = 1.0,
    inherit.aes = FALSE
  ) +
  geom_sf(
    data = city_outline,
    fill = NA,
    color = "white",
    linewidth = 0.65,
    inherit.aes = FALSE
  ) +
  labs(
    title = "Burglary Spatial Intensity (2D Binned Map)",
    x = "Longitude",
    y = "Latitude",
    fill = "Count"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "maps", "eda_burglary_bin2d.png"),
  plot = p_bin2d, width = 8, height = 8, dpi = 300
)

# ========= 6. Community Area Aggregated Statistics =========
if ("community_area" %in% names(crime_clean)) {
  
  community_counts <- crime_clean %>%
    filter(!is.na(community_area)) %>%
    count(community_area, name = "burglary_count") %>%
    arrange(desc(burglary_count))
  
  write_csv(
    community_counts,
    file.path("outputs", "tables", "community_area_counts.csv")
  )
  
  top_15_community <- community_counts %>%
    slice_head(n = 15)
  
  write_csv(
    top_15_community,
    file.path("outputs", "tables", "top15_community_areas.csv")
  )
  
  p_top_community <- ggplot(
    top_15_community %>%
      mutate(community_area = factor(community_area, levels = rev(community_area))),
    aes(x = community_area, y = burglary_count)
  ) +
    geom_col() +
    coord_flip() +
    labs(
      title = "Top 15 Community Areas by Burglary Count",
      x = "Community Area",
      y = "Count"
    ) +
    theme_minimal()
  
  ggsave(
    filename = file.path("outputs", "figures", "eda_top15_community_areas_bar.png"),
    plot = p_top_community, width = 8, height = 6, dpi = 300
  )
  
} else {
  cat("community_area field not found, skipping community aggregated statistics.\n")
}

# ========= 7. Auto-generate choropleth map if community boundary file exists =========
# Keeping inner boundaries of community areas here, as the core of this map is the community units
id_candidates <- c("area_num_1", "area_numbe", "area_number", "community_area", "community")
id_col <- id_candidates[id_candidates %in% names(community_sf)][1]

if ("community_area" %in% names(crime_clean) && !is.na(id_col) && length(id_col) > 0) {
  
  community_polygons <- community_sf %>%
    mutate(
      community_area = suppressWarnings(as.integer(.data[[id_col]]))
    )
  
  community_counts_map <- crime_clean %>%
    filter(!is.na(community_area)) %>%
    count(community_area, name = "burglary_count")
  
  community_map <- community_polygons %>%
    left_join(community_counts_map, by = "community_area") %>%
    mutate(
      burglary_count = replace_na(burglary_count, 0)
    )
  
  p_choropleth <- ggplot(community_map) +
    geom_sf(aes(fill = burglary_count), color = "white", linewidth = 0.15) +
    scale_fill_viridis_c(option = "C") +
    labs(
      title = "Burglary Counts by Community Area",
      fill = "Count"
    ) +
    theme_minimal()
  
  ggsave(
    filename = file.path("outputs", "maps", "eda_community_area_choropleth.png"),
    plot = p_choropleth, width = 8, height = 8, dpi = 300
  )
  
  cat("Community choropleth map generated: outputs/maps/eda_community_area_choropleth.png\n")
  
} else {
  cat("Boundary file read, but community ID field not recognized, skipping choropleth.\n")
}

# ========= 8. Console Output =========
cat("\nSpatial exploratory analysis complete.\n")
cat("Newly saved files:\n")
cat("- outputs/maps/eda_burglary_points.png\n")
cat("- outputs/maps/eda_burglary_bin2d.png\n")

if ("community_area" %in% names(crime_clean)) {
  cat("- outputs/tables/community_area_counts.csv\n")
  cat("- outputs/tables/top15_community_areas.csv\n")
  cat("- outputs/figures/eda_top15_community_areas_bar.png\n")
}