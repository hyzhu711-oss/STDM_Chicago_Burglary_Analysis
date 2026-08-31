library(tidyverse)
library(sf)
library(spdep)
library(readr)
library(lubridate)
library(janitor)

source(file.path("src", "utils_spatial.R"))

# ========= 1. Read weekly panel =========
weekly_panel <- readRDS(file.path("data_processed", "burglary_weekly_panel.rds"))

# ========= 2. Read local Community Area boundary =========
boundary_path <- file.path("data_raw", "chicago_community_areas.geojson")

if (!file.exists(boundary_path)) {
  stop("Local boundary file not found: data_raw/chicago_community_areas.geojson. Please download it manually and place it in this directory.")
}

community_sf <- st_read(boundary_path, quiet = TRUE) %>%
  janitor::clean_names()

# ========= 3. Identify community_area ID field =========
id_col <- identify_community_id(community_sf)

community_sf <- community_sf %>%
  mutate(
    community_area = as.integer(.data[[id_col]])
  ) %>%
  filter(!is.na(community_area))

# ========= 4. Calculate mean weekly burglary intensity for each community =========
community_summary <- weekly_panel %>%
  group_by(community_area) %>%
  summarise(
    total_burglary = sum(burglary_count),
    mean_weekly_burglary = mean(burglary_count),
    sd_weekly_burglary = sd(burglary_count),
    prop_zero_weeks = mean(burglary_count == 0),
    .groups = "drop"
  )

# Project to UTM to calculate area
community_sf_proj <- st_transform(community_sf, 26916) %>%
  mutate(
    area_km2 = as.numeric(st_area(geometry)) / 1e6
  )

community_map <- community_sf_proj %>%
  left_join(community_summary, by = "community_area") %>%
  mutate(
    total_burglary = replace_na(total_burglary, 0),
    mean_weekly_burglary = replace_na(mean_weekly_burglary, 0),
    sd_weekly_burglary = replace_na(sd_weekly_burglary, 0),
    prop_zero_weeks = replace_na(prop_zero_weeks, 1),
    mean_weekly_density = mean_weekly_burglary / area_km2
  )

# ========= 5. Global Moran's I =========
nb <- poly2nb(community_map, queen = TRUE)
lw <- nb2listw(nb, style = "W", zero.policy = TRUE)

set.seed(42)
global_moran_mc <- moran.mc(
  x = community_map$mean_weekly_density,
  listw = lw,
  nsim = 9999,
  zero.policy = TRUE
)

global_moran_table <- tibble(
  variable = "mean_weekly_density",
  moran_i = as.numeric(global_moran_mc$statistic),
  p_value = global_moran_mc$p.value
)

write_csv(
  global_moran_table,
  file.path("outputs", "tables", "global_moran_mean_weekly_density.csv")
)

# ========= 6. Local Moran's I =========
local_moran <- localmoran_perm(
  x = community_map$mean_weekly_density,
  listw = lw,
  nsim = 9999,
  iseed = 42,
  zero.policy = TRUE
)

z_val <- as.numeric(scale(community_map$mean_weekly_density))
lag_z <- lag.listw(lw, z_val, zero.policy = TRUE)

community_map <- community_map %>%
  mutate(
    local_i = local_moran[, 1],
    local_p_permutation = local_moran[, "Pr(z != E(Ii)) Sim"],
    local_p_fdr = p.adjust(local_p_permutation, method = "BH"),
    z_val = z_val,
    lag_z = lag_z,
    cluster_direction = case_when(
      z_val > 0 & lag_z > 0 ~ "HH",
      z_val < 0 & lag_z < 0 ~ "LL",
      z_val > 0 & lag_z < 0 ~ "HL",
      z_val < 0 & lag_z > 0 ~ "LH",
      TRUE ~ "Non-sig"
    ),
    moran_cluster_unadjusted = if_else(
      local_p_permutation < 0.05, cluster_direction, "Non-sig"
    ),
    moran_cluster_fdr = if_else(
      local_p_fdr < 0.05, cluster_direction, "Non-sig"
    ),
    moran_cluster = moran_cluster_fdr
  )

write_csv(
  st_drop_geometry(
    community_map %>%
      dplyr::select(
        community_area,
        area_km2,
        total_burglary,
        mean_weekly_burglary,
        mean_weekly_density,
        local_i,
        local_p_permutation,
        local_p_fdr,
        moran_cluster_unadjusted,
        moran_cluster_fdr,
        moran_cluster
      )
  ),
  file.path("outputs", "tables", "local_moran_community_values.csv")
)

cluster_levels <- c("HH", "LL", "HL", "LH", "Non-sig")
summarise_clusters <- function(data, cluster_col, rule_label) {
  data %>%
    st_drop_geometry() %>%
    count(cluster = .data[[cluster_col]], name = "n_community_areas") %>%
    complete(cluster = cluster_levels, fill = list(n_community_areas = 0L)) %>%
    mutate(significance_rule = rule_label, .before = 1)
}

local_moran_summary <- bind_rows(
  summarise_clusters(community_map, "moran_cluster_unadjusted", "Permutation p < 0.05"),
  summarise_clusters(community_map, "moran_cluster_fdr", "BH-FDR q < 0.05")
)

write_csv(
  local_moran_summary,
  file.path("outputs", "tables", "local_moran_cluster_summary.csv")
)

# ========= 7. Mean weekly burglary density choropleth map =========
p_density <- ggplot(community_map) +
  geom_sf(aes(fill = mean_weekly_density), color = "white", linewidth = 0.2) +
  scale_fill_viridis_c(option = "C") +
  labs(
    title = "Mean Weekly Burglary Density by Community Area",
    fill = "Burglary / km2 / week"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "maps", "moran_mean_weekly_density_choropleth.png"),
  plot = p_density,
  width = 8,
  height = 8,
  dpi = 300
)

# ========= 8. Local Moran cluster map =========
community_map$moran_cluster <- factor(community_map$moran_cluster, levels = cluster_levels)
community_map$moran_cluster_unadjusted <- factor(
  community_map$moran_cluster_unadjusted,
  levels = cluster_levels
)

p_local_cluster <- ggplot(community_map) +
  geom_sf(aes(fill = moran_cluster), color = "white", linewidth = 0.2) +
  scale_fill_manual(
    values = c(
      "HH" = "#d7191c",
      "LL" = "#2c7bb6",
      "HL" = "#fdae61",
      "LH" = "#abd9e9",
      "Non-sig" = "grey85"
    ),
    drop = FALSE
  ) +
  labs(
    title = "Local Moran's I Clusters of Mean Weekly Burglary Density",
    subtitle = "9,999 conditional permutations; Benjamini-Hochberg FDR < 0.05",
    fill = "Cluster"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "maps", "local_moran_cluster_map.png"),
  plot = p_local_cluster,
  width = 8,
  height = 8,
  dpi = 300
)

p_local_cluster_unadjusted <- ggplot(community_map) +
  geom_sf(aes(fill = moran_cluster_unadjusted), color = "white", linewidth = 0.2) +
  scale_fill_manual(
    values = c(
      "HH" = "#d7191c",
      "LL" = "#2c7bb6",
      "HL" = "#fdae61",
      "LH" = "#abd9e9",
      "Non-sig" = "grey85"
    ),
    drop = FALSE
  ) +
  labs(
    title = "Exploratory Local Moran's I Cluster Map",
    subtitle = "9,999 conditional permutations; unadjusted p < 0.05",
    fill = "Cluster"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "maps", "local_moran_cluster_map_unadjusted.png"),
  plot = p_local_cluster_unadjusted,
  width = 8,
  height = 8,
  dpi = 300
)

# ========= 9. Citywide weekly ACF =========
city_weekly <- weekly_panel %>%
  group_by(week_start) %>%
  summarise(
    city_burglary = sum(burglary_count),
    .groups = "drop"
  )

acf_obj <- acf(city_weekly$city_burglary, plot = FALSE, lag.max = 24)

acf_df <- tibble(
  lag = as.numeric(acf_obj$lag)[-1],
  acf = as.numeric(acf_obj$acf)[-1]
)

conf_bound <- 1.96 / sqrt(nrow(city_weekly))

p_acf <- ggplot(acf_df, aes(x = lag, y = acf)) +
  geom_col() +
  geom_hline(yintercept = 0) +
  geom_hline(yintercept = c(-conf_bound, conf_bound), linetype = "dashed", color = "red") +
  labs(
    title = "ACF of Citywide Weekly Burglary Counts",
    x = "Lag (weeks)",
    y = "ACF"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "figures", "citywide_weekly_acf.png"),
  plot = p_acf,
  width = 8,
  height = 5,
  dpi = 300
)

cat("\nMoran's I and ACF analysis complete.\n")
cat("Newly saved files:\n")
cat("- outputs/tables/global_moran_mean_weekly_density.csv\n")
cat("- outputs/tables/local_moran_community_values.csv\n")
cat("- outputs/tables/local_moran_cluster_summary.csv\n")
cat("- outputs/maps/moran_mean_weekly_density_choropleth.png\n")
cat("- outputs/maps/local_moran_cluster_map.png\n")
cat("- outputs/maps/local_moran_cluster_map_unadjusted.png\n")
cat("- outputs/figures/citywide_weekly_acf.png\n")
