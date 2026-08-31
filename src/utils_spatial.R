normal_reference_bandwidth_2d <- function(coords) {
  if (!is.matrix(coords) || ncol(coords) < 2L || nrow(coords) < 2L) {
    stop("coords must be a two-column matrix with at least two observations.")
  }

  robust_scale <- function(x) {
    candidates <- c(stats::sd(x), stats::IQR(x) / 1.34)
    candidates <- candidates[is.finite(candidates) & candidates > 0]
    if (length(candidates) == 0L) {
      stop("Unable to estimate a positive KDE bandwidth from the coordinates.")
    }
    min(candidates)
  }

  n <- nrow(coords)
  c(
    x = 1.06 * robust_scale(coords[, 1]) * n^(-1 / 6),
    y = 1.06 * robust_scale(coords[, 2]) * n^(-1 / 6)
  )
}

build_masked_kde_grid <- function(points_sf, city_polygon, grid_n = 250L,
                                  bandwidth = NULL) {
  if (!inherits(points_sf, "sf") || !inherits(city_polygon, "sf")) {
    stop("points_sf and city_polygon must both be sf objects.")
  }
  if (is.na(sf::st_crs(points_sf)) || is.na(sf::st_crs(city_polygon))) {
    stop("Both spatial objects must have a valid CRS.")
  }

  points_projected <- sf::st_transform(points_sf, sf::st_crs(city_polygon))
  coords <- sf::st_coordinates(points_projected)
  coords <- coords[is.finite(coords[, 1]) & is.finite(coords[, 2]), 1:2, drop = FALSE]

  if (nrow(coords) == 0L) {
    stop("No finite point coordinates are available for KDE.")
  }

  if (is.null(bandwidth)) {
    bandwidth <- normal_reference_bandwidth_2d(coords)
  }

  city_bbox <- sf::st_bbox(city_polygon)
  kde <- MASS::kde2d(
    x = coords[, 1],
    y = coords[, 2],
    n = c(grid_n, grid_n),
    h = bandwidth,
    lims = c(city_bbox[["xmin"]], city_bbox[["xmax"]],
             city_bbox[["ymin"]], city_bbox[["ymax"]])
  )

  grid <- expand.grid(x = kde$x, y = kde$y) %>%
    dplyr::mutate(
      grid_id = dplyr::row_number(),
      intensity_per_km2 = as.vector(kde$z) * nrow(coords) * 1e6
    )

  grid_sf <- sf::st_as_sf(
    grid,
    coords = c("x", "y"),
    crs = sf::st_crs(city_polygon),
    remove = FALSE
  )
  inside_city <- lengths(sf::st_within(grid_sf, city_polygon)) > 0L

  list(
    grid = grid_sf[inside_city, ],
    points = points_projected,
    bandwidth = as.numeric(bandwidth),
    cell_width_m = mean(diff(kde$x)),
    cell_height_m = mean(diff(kde$y)),
    n_points = nrow(coords)
  )
}

identify_community_id <- function(community_sf) {
  candidates <- c(
    "area_num_1", "area_numbe", "area_number",
    "community_area", "community"
  )
  id_col <- candidates[candidates %in% names(community_sf)][1]
  if (length(id_col) == 0L || is.na(id_col)) {
    stop("Failed to identify the community-area ID field.")
  }
  id_col
}
