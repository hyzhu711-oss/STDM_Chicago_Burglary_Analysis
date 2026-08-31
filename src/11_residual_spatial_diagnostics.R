library(tidyverse)
library(sf)
library(spdep)
library(readr)
library(janitor)
library(ggplot2)

source(file.path("src", "utils_spatial.R"))

all_predictions <- bind_rows(
  read_csv(file.path("outputs", "tables", "baseline_predictions.csv"), show_col_types = FALSE),
  read_csv(file.path("outputs", "tables", "nb_predictions.csv"), show_col_types = FALSE),
  read_csv(file.path("outputs", "tables", "rf_predictions.csv"), show_col_types = FALSE)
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

neighbors <- poly2nb(community_sf, queen = TRUE)
weights <- nb2listw(neighbors, style = "W", zero.policy = TRUE)

residual_moran <- all_predictions %>%
  group_by(model, community_area) %>%
  summarise(mean_residual = mean(residual), .groups = "drop") %>%
  group_split(model) %>%
  map_dfr(function(model_residuals) {
    aligned <- community_sf %>%
      st_drop_geometry() %>%
      dplyr::select(community_area) %>%
      left_join(model_residuals, by = "community_area")
    if (anyNA(aligned$mean_residual)) {
      stop("Residual diagnostics found a missing community area.")
    }
    model_name <- unique(model_residuals$model)
    set.seed(42 + match(model_name, sort(unique(all_predictions$model))))
    test <- moran.mc(
      aligned$mean_residual,
      listw = weights,
      nsim = 9999,
      zero.policy = TRUE
    )
    tibble(
      model = model_name,
      residual_moran_i = as.numeric(test$statistic),
      permutation_p_value = test$p.value,
      n_permutations = 9999L
    )
  })

write_csv(
  residual_moran,
  file.path("outputs", "tables", "residual_moran_by_model.csv")
)

model_metrics <- read_csv(
  file.path("outputs", "tables", "model_comparison_metrics.csv"),
  show_col_types = FALSE
)
best_model <- model_metrics %>%
  filter(metric == "RMSE") %>%
  slice_min(value, n = 1, with_ties = FALSE) %>%
  pull(model)

best_residuals <- all_predictions %>%
  filter(model == best_model) %>%
  group_by(community_area) %>%
  summarise(mean_residual = mean(residual), .groups = "drop")
residual_map <- community_sf %>% left_join(best_residuals, by = "community_area")

p_residual <- ggplot(residual_map) +
  geom_sf(aes(fill = mean_residual), color = "white", linewidth = 0.2) +
  scale_fill_gradient2(
    low = "#2c7bb6", mid = "white", high = "#d7191c", midpoint = 0
  ) +
  labs(
    title = paste("Mean 2025 Residual by Community Area:", best_model),
    subtitle = "Positive values indicate underprediction",
    fill = "Mean residual"
  ) +
  theme_minimal()
ggsave(
  file.path("outputs", "maps", "best_model_residual_map.png"),
  p_residual, width = 8, height = 8, dpi = 300
)

cat("\nResidual spatial diagnostics complete.\n")
print(residual_moran)
