library(tidyverse)
library(lubridate)
library(readr)

# ========= 1. Read cleaned data =========
crime_clean <- readRDS(file.path("data_processed", "crime_clean.rds"))

# ========= 2. Basic checks =========
if (!("community_area" %in% names(crime_clean))) {
  stop("The 'community_area' field does not exist in crime_clean, panel data cannot be constructed.")
}

panel_source <- crime_clean %>%
  filter(
    !is.na(community_area),
    !is.na(week_start),
    !is.na(date)
  ) %>%
  mutate(
    community_area = as.integer(community_area),
    week_start = as.Date(week_start),
    event_date = as.Date(date)
  )

if (nrow(panel_source) == 0) {
  stop("No data available for panel construction after filtering.")
}

# ========= 3. Identify full week boundaries =========
analysis_start <- min(panel_source$event_date)
analysis_end   <- max(panel_source$event_date)

# First full week: If the start date is not Monday, start from Monday of the following week
first_full_week <- floor_date(analysis_start, unit = "week", week_start = 1)
if (first_full_week < analysis_start) {
  first_full_week <- first_full_week + weeks(1)
}

# Last full week: Requires week_start + 6 days to still fall within the analysis period
last_full_week <- floor_date(analysis_end, unit = "week", week_start = 1)
if (last_full_week + days(6) > analysis_end) {
  last_full_week <- last_full_week - weeks(1)
}

if (first_full_week > last_full_week) {
  stop("Invalid full week range, please check the original date range.")
}

cat("Original analysis time range: ", as.character(analysis_start), "to", as.character(analysis_end), "\n")
cat("Retained full week range: ", as.character(first_full_week), "to", as.character(last_full_week), "\n")

# ========= 4. Aggregate by community_area × week =========
weekly_area_counts <- panel_source %>%
  count(community_area, week_start, name = "burglary_count") %>%
  filter(
    week_start >= first_full_week,
    week_start <= last_full_week
  ) %>%
  arrange(community_area, week_start)

# ========= 5. Complete into a full panel =========
all_areas <- sort(unique(weekly_area_counts$community_area))
all_weeks <- seq.Date(
  from = first_full_week,
  to   = last_full_week,
  by   = "week"
)

weekly_panel <- expand_grid(
  community_area = all_areas,
  week_start = all_weeks
) %>%
  left_join(weekly_area_counts, by = c("community_area", "week_start")) %>%
  mutate(
    burglary_count = replace_na(burglary_count, 0L),
    year = year(week_start),
    month = month(week_start),
    week_of_year = isoweek(week_start)
  ) %>%
  arrange(community_area, week_start)

# ========= 6. Panel quality summary =========
panel_summary <- tibble(
  metric = c(
    "analysis_start",
    "analysis_end",
    "first_full_week",
    "last_full_week",
    "n_community_areas",
    "n_weeks",
    "n_panel_rows",
    "zero_count_share"
  ),
  value = c(
    as.character(analysis_start),
    as.character(analysis_end),
    as.character(first_full_week),
    as.character(last_full_week),
    n_distinct(weekly_panel$community_area),
    n_distinct(weekly_panel$week_start),
    nrow(weekly_panel),
    mean(weekly_panel$burglary_count == 0)
  )
)

print(panel_summary)

# ========= 7. Total statistics for each community =========
community_totals <- weekly_panel %>%
  group_by(community_area) %>%
  summarise(
    total_burglary = sum(burglary_count),
    mean_weekly_burglary = mean(burglary_count),
    max_weekly_burglary = max(burglary_count),
    .groups = "drop"
  ) %>%
  arrange(desc(total_burglary))

print(head(community_totals, 10))

# ========= 8. Save results =========
saveRDS(
  weekly_panel,
  file.path("data_processed", "burglary_weekly_panel.rds")
)

write_csv(
  weekly_panel,
  file.path("outputs", "tables", "burglary_weekly_panel.csv")
)

write_csv(
  panel_summary,
  file.path("outputs", "tables", "weekly_panel_summary.csv")
)

write_csv(
  community_totals,
  file.path("outputs", "tables", "weekly_panel_community_totals.csv")
)

cat("\nWeekly panel construction complete.\n")
cat("Newly saved files:\n")
cat("- data_processed/burglary_weekly_panel.rds\n")
cat("- outputs/tables/burglary_weekly_panel.csv\n")
cat("- outputs/tables/weekly_panel_summary.csv\n")
cat("- outputs/tables/weekly_panel_community_totals.csv\n")