library(tidyverse)
library(lubridate)
library(janitor)
library(sf)
library(readr)

# ========= 1. File Path =========
raw_file <- file.path("data_raw", "chicago_burglary_2020_2025_snapshot.csv")

if (!file.exists(raw_file)) {
  stop("Original CSV file not found, please check the path: ", raw_file)
}

# ========= 2. Read Data =========
crime_raw <- read_csv(raw_file, show_col_types = FALSE) %>%
  clean_names()

cat("Original data dimensions: ", nrow(crime_raw), "rows,", ncol(crime_raw), "columns\n")

cat("Original field names:\n")
print(names(crime_raw))

# ========= 3. Required Fields Check =========
required_cols <- c("date", "primary_type", "latitude", "longitude")
missing_cols <- setdiff(required_cols, names(crime_raw))

if (length(missing_cols) > 0) {
  stop("Missing required fields: ", paste(missing_cols, collapse = ", "))
}

# ========= 4. Parse Dates =========
crime_clean <- crime_raw %>%
  mutate(
    date = mdy_hms(date, tz = "America/Chicago"),
    year = year(date),
    month = month(date),
    month_label = month(date, label = TRUE, abbr = TRUE),
    week = isoweek(date),
    yday = yday(date),
    wday = wday(date, label = TRUE, abbr = TRUE, week_start = 1),
    hour = hour(date),
    date_only = as_date(date),
    week_start = floor_date(date, unit = "week", week_start = 1)
  )

# ========= 5. Filter for burglary and time range =========
crime_clean <- crime_clean %>%
  filter(
    primary_type == "BURGLARY",
    date >= ymd_hms("2020-01-01 00:00:00", tz = "America/Chicago"),
    date <= ymd_hms("2025-12-31 23:59:59", tz = "America/Chicago")
  )

# ========= 6. Remove missing coordinates =========
crime_clean <- crime_clean %>%
  filter(
    !is.na(latitude),
    !is.na(longitude)
  )

# ========= 7. Convert community_area to integer if it exists =========
if ("community_area" %in% names(crime_clean)) {
  crime_clean <- crime_clean %>%
    mutate(community_area = as.integer(community_area))
}

# ========= 8. Deduplicate =========
if ("id" %in% names(crime_clean)) {
  crime_clean <- crime_clean %>%
    distinct(id, .keep_all = TRUE)
} else if (all(c("case_number", "date", "latitude", "longitude") %in% names(crime_clean))) {
  crime_clean <- crime_clean %>%
    distinct(case_number, date, latitude, longitude, .keep_all = TRUE)
}

# ========= 9. Convert to sf =========
crime_sf <- st_as_sf(
  crime_clean,
  coords = c("longitude", "latitude"),
  crs = 4326,
  remove = FALSE
)

# ========= 10. Summary Table =========
summary_table <- tibble(
  metric = c(
    "Number of records",
    "Earliest time",
    "Latest time",
    "Number of years",
    "Contains community_area field?"
  ),
  value = c(
    nrow(crime_clean),
    as.character(min(crime_clean$date, na.rm = TRUE)),
    as.character(max(crime_clean$date, na.rm = TRUE)),
    n_distinct(crime_clean$year),
    ifelse("community_area" %in% names(crime_clean), "Yes", "No")
  )
)

print(summary_table)

yearly_counts <- crime_clean %>%
  count(year, name = "burglary_count") %>%
  arrange(year)

monthly_counts <- crime_clean %>%
  count(year, month, name = "burglary_count") %>%
  arrange(year, month)

weekly_counts <- crime_clean %>%
  count(week_start, name = "burglary_count") %>%
  arrange(week_start)

print(yearly_counts)

# ========= 11. Save Results =========
write_csv(summary_table, file.path("outputs", "tables", "data_summary.csv"))
write_csv(yearly_counts, file.path("outputs", "tables", "yearly_counts.csv"))
write_csv(monthly_counts, file.path("outputs", "tables", "monthly_counts.csv"))
write_csv(weekly_counts, file.path("outputs", "tables", "weekly_counts.csv"))

saveRDS(crime_clean, file.path("data_processed", "crime_clean.rds"))
saveRDS(crime_sf, file.path("data_processed", "crime_points_sf.rds"))

cat("\nCleaning complete.\n")
cat("Saved files:\n")
cat("- data_processed/crime_clean.rds\n")
cat("- data_processed/crime_points_sf.rds\n")
cat("- outputs/tables/data_summary.csv\n")
cat("- outputs/tables/yearly_counts.csv\n")
cat("- outputs/tables/monthly_counts.csv\n")
cat("- outputs/tables/weekly_counts.csv\n")