library(tidyverse)
library(lubridate)
library(readr)

# ========= 1. Read the cleaned data =========
crime_clean <- readRDS(file.path("data_processed", "crime_clean.rds"))

# ========= 2. Construct additional time fields (just to be safe) =========
crime_clean <- crime_clean %>%
  mutate(
    month_start = floor_date(date, unit = "month"),
    weekday_num = wday(date, week_start = 1),
    weekday_eng = case_when(
      weekday_num == 1 ~ "Mon",
      weekday_num == 2 ~ "Tue",
      weekday_num == 3 ~ "Wed",
      weekday_num == 4 ~ "Thu",
      weekday_num == 5 ~ "Fri",
      weekday_num == 6 ~ "Sat",
      weekday_num == 7 ~ "Sun",
      TRUE ~ NA_character_
    ),
    weekday_eng = factor(
      weekday_eng,
      levels = c("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
    ),
    hour = hour(date)
  )

# ========= 3. Generate summary tables =========

# 3.1 Yearly statistics
yearly_counts <- crime_clean %>%
  count(year, name = "burglary_count") %>%
  arrange(year)

# 3.2 Monthly statistics
monthly_counts <- crime_clean %>%
  count(month_start, name = "burglary_count") %>%
  arrange(month_start)

# 3.3 Weekly statistics
weekly_counts <- crime_clean %>%
  count(week_start, name = "burglary_count") %>%
  arrange(week_start)

# 3.4 Day of week statistics
weekday_counts <- crime_clean %>%
  count(weekday_eng, name = "burglary_count") %>%
  arrange(weekday_eng)

# 3.5 Hourly statistics
hourly_counts <- crime_clean %>%
  count(hour, name = "burglary_count") %>%
  complete(hour = 0:23, fill = list(burglary_count = 0)) %>%
  arrange(hour)

# 3.6 Day of week x Hour heatmap table
weekday_hour_counts <- crime_clean %>%
  count(weekday_eng, hour, name = "burglary_count") %>%
  complete(weekday_eng, hour = 0:23, fill = list(burglary_count = 0))

# ========= 4. Save tables =========
write_csv(weekday_counts, file.path("outputs", "tables", "weekday_counts.csv"))
write_csv(hourly_counts, file.path("outputs", "tables", "hourly_counts.csv"))
write_csv(weekday_hour_counts, file.path("outputs", "tables", "weekday_hour_counts.csv"))

# ========= 5. Plotting =========

# 5.1 Yearly trend plot
p_year <- ggplot(yearly_counts, aes(x = factor(year), y = burglary_count)) +
  geom_col() +
  labs(
    title = "Annual Burglary Counts in Chicago",
    x = "Year",
    y = "Count"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "figures", "eda_yearly_counts.png"),
  plot = p_year, width = 8, height = 5, dpi = 300
)

# 5.2 Monthly trend plot
p_month <- ggplot(monthly_counts, aes(x = month_start, y = burglary_count)) +
  geom_line() +
  labs(
    title = "Monthly Burglary Trend in Chicago",
    x = "Month",
    y = "Count"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "figures", "eda_monthly_trend.png"),
  plot = p_month, width = 10, height = 5, dpi = 300
)

# 5.3 Weekly trend plot
p_week <- ggplot(weekly_counts, aes(x = week_start, y = burglary_count)) +
  geom_line() +
  labs(
    title = "Weekly Burglary Trend in Chicago",
    x = "Week",
    y = "Count"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "figures", "eda_weekly_trend.png"),
  plot = p_week, width = 10, height = 5, dpi = 300
)

# 5.4 Day of week distribution plot
p_weekday <- ggplot(weekday_counts, aes(x = weekday_eng, y = burglary_count)) +
  geom_col() +
  labs(
    title = "Burglary Counts by Day of Week",
    x = "Day of Week",
    y = "Count"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "figures", "eda_weekday_counts.png"),
  plot = p_weekday, width = 8, height = 5, dpi = 300
)

# 5.5 Hourly distribution plot
p_hour <- ggplot(hourly_counts, aes(x = hour, y = burglary_count)) +
  geom_line() +
  scale_x_continuous(breaks = 0:23) +
  labs(
    title = "Burglary Counts by Hour of Day",
    x = "Hour",
    y = "Count"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "figures", "eda_hourly_counts.png"),
  plot = p_hour, width = 10, height = 5, dpi = 300
)

# 5.6 Day of week x Hour heatmap plot
p_heat <- ggplot(weekday_hour_counts, aes(x = hour, y = weekday_eng, fill = burglary_count)) +
  geom_tile() +
  scale_x_continuous(breaks = 0:23) +
  labs(
    title = "Burglary Intensity by Day of Week and Hour",
    x = "Hour",
    y = "Day of Week",
    fill = "Count"
  ) +
  theme_minimal()

ggsave(
  filename = file.path("outputs", "figures", "eda_weekday_hour_heatmap.png"),
  plot = p_heat, width = 10, height = 5, dpi = 300
)

# ========= 6. Console output =========
cat("\nTemporal exploratory analysis complete.\n")
cat("Newly saved files:\n")
cat("- outputs/tables/weekday_counts.csv\n")
cat("- outputs/tables/hourly_counts.csv\n")
cat("- outputs/tables/weekday_hour_counts.csv\n")
cat("- outputs/figures/eda_yearly_counts.png\n")
cat("- outputs/figures/eda_monthly_trend.png\n")
cat("- outputs/figures/eda_weekly_trend.png\n")
cat("- outputs/figures/eda_weekday_counts.png\n")
cat("- outputs/figures/eda_hourly_counts.png\n")
cat("- outputs/figures/eda_weekday_hour_heatmap.png\n")