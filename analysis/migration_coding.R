###################################################
# This script describes migration coding by migration status
#
# Author: Yamina Boukari
#   Bennett Institute for Applied Data Science
#   University of Oxford, 2026
#
###################################################

# This script summarises:
#   1) the number of individuals in each migration status group
#   2) the number of individuals with migration-related codes
#   3) the total number of migration-related codes
#   4) the distribution of the number of migration-related codes
#      among all individuals and among those with at least one code
#   5) the time from first practice registration to first migration code
#   6) the time from birth to first migration code
#
# Summary statistics are suppressed where they are based on
# seven or fewer individuals.

# Load packages

library(tidyverse)
library(here)
library(arrow)
library(fs)

# Create output directory

output_dir <- here::here("output", "tables")
fs::dir_create(output_dir)

# Define input and output files

cohort_file <- "output/cohorts/full_study_cohort.arrow"
output_file <- "output/tables/migration_coding_summary.csv"

# Import dataset

cohort <- read_feather(cohort_file) %>%
rename(
    migrant_or_non_migrant_related_codes = number_of_migration_codes_withdoe) %>%
  mutate(
    across(
      where(is.ordered),
      ~ factor(as.character(.x))
    )
  )

# Define variables describing time to first migration code

timing_vars <- c(
  "time_from_1st_pracreg_first_migration_code_days_withdoe",
  "time_from_1st_pracreg_first_migration_code_months_withdoe",
  "time_from_birth_first_migration_code_days_withdoe",
  "time_from_birth_first_migration_code_months_withdoe"
)

# #############################################################################
# Functions for statistical disclosure control
# #############################################################################

# Rounding function taken from:
# https://github.com/opensafely/death-report/blob/main/analysis/Table_DoD.R
# (accessed 19/01/26)

## retain counts of zero, suppress counts between 1 and 7,
## and round counts greater than 7 to the nearest 5

rounding <- function(vars) {
  case_when(
    vars == 0 ~ 0,
    vars > 7 ~ round(vars / 5) * 5
  )
}

# Number of individuals with non-missing values

safe_n <- function(x) {
  rounding(sum(!is.na(x)))
}

# Median

## suppress where based on seven or fewer individuals

safe_median <- function(x) {

  if (sum(!is.na(x)) <= 7) {
    return(NA_real_)
  }

  median(x, na.rm = TRUE)
}

# Mean

## suppress where based on seven or fewer individuals

safe_mean <- function(x) {

  if (sum(!is.na(x)) <= 7) {
    return(NA_real_)
  }

  mean(x, na.rm = TRUE)
}

# Standard deviation

## suppress where based on seven or fewer individuals

safe_sd <- function(x) {

  if (sum(!is.na(x)) <= 7) {
    return(NA_real_)
  }

  sd(x, na.rm = TRUE)
}

# Quantiles

## suppress where based on seven or fewer individuals

safe_quantile <- function(x, prob) {

  if (sum(!is.na(x)) <= 7) {
    return(NA_real_)
  }

  quantile(
    x,
    probs = prob,
    na.rm = TRUE,
    names = FALSE
  )
}

# Total number of migration-related codes

## suppress where seven or fewer individuals contribute
## at least one migration-related code
##
## this prevents the release of a large number of clinical
## codes contributed by a small number of individuals

safe_total_codes <- function(x) {

  n_contributing <- sum(x > 0, na.rm = TRUE)

  if (n_contributing == 0 && all(!is.na(x))) {
    return(0)
  }

  if (n_contributing <= 7) {
    return(NA_real_)
  }

  rounding(sum(x, na.rm = TRUE))
}

# #############################################################################
# Summarise migration coding by migration status
# #############################################################################

migration_coding_summary <- cohort %>%
  group_by(migration_status = mig_status_3_cat_withdoe) %>%
  summarise(

    # Total number of individuals in each migration status group

    n_overall = rounding(n()),

    # Number of individuals with at least one migration-related code
    # (including date of UK entry codes)

    n_number_people_with_codes = rounding(
      sum(migrant_or_non_migrant_related_codes > 0, na.rm = TRUE)
    ),

    # Total number of migration-related codes
    # (including date of UK entry codes)

    total_number_of_codes = safe_total_codes(
      migrant_or_non_migrant_related_codes
    ),

    # Distribution of the number of migration-related codes
    # among all individuals in each migration status group
    #
    # Individuals with zero migration-related codes are included

    across(
      migrant_or_non_migrant_related_codes,
      list(
        n = ~ safe_n(.x),
        median = ~ safe_median(.x),
        q25 = ~ safe_quantile(.x, 0.25),
        q75 = ~ safe_quantile(.x, 0.75),
        mean = ~ safe_mean(.x),
        sd = ~ safe_sd(.x)
      ),
      .names = "{.fn}_{.col}"
    ),

    # Distribution of the number of migration-related codes
    # among individuals with at least one migration-related code
    #
    # Individuals with zero migration-related codes are excluded

    across(
      migrant_or_non_migrant_related_codes,
      list(
        median = ~ safe_median(.x[.x > 0 & !is.na(.x)]),
        q25 = ~ safe_quantile(.x[.x > 0 & !is.na(.x)], 0.25),
        q75 = ~ safe_quantile(.x[.x > 0 & !is.na(.x)], 0.75),
        mean = ~ safe_mean(.x[.x > 0 & !is.na(.x)]),
        sd = ~ safe_sd(.x[.x > 0 & !is.na(.x)])
      ),
      .names = "{.fn}_{.col}_among_coded"
    ),

    # Distribution of time to first migration code
    #
    # Summary statistics are calculated among individuals
    # with non-missing values for each timing variable
    #
    # The number of individuals contributing to each summary
    # statistic is also reported

    across(
      all_of(timing_vars),
      list(
        n = ~ safe_n(.x),
        median = ~ safe_median(.x),
        q25 = ~ safe_quantile(.x, 0.25),
        q75 = ~ safe_quantile(.x, 0.75)
      ),
      .names = "{.fn}_{.col}"
    ),

    .groups = "drop"
  )

# #############################################################################
# Reshape summary table into long format
# #############################################################################

# Separate the name of each variable from its summary statistic
# to facilitate the production of tables and figures

migration_coding_summary_long <- migration_coding_summary %>%

  pivot_longer(
    cols = -migration_status,
    names_to = "measure",
    values_to = "value"
  ) %>%

  mutate(

    # Identify summary statistic

    statistic = case_when(
      measure == "n" ~ "n",
      TRUE ~ str_extract(measure, "^[^_]+")
    ),

    # Identify variable being summarised

    variable = case_when(
      measure == "number_overall" ~ "population",
      TRUE ~ str_remove(measure, "^[^_]+_")
    ),

    # Remove the _withdoe suffix from variable names

    variable = str_remove(variable, "_withdoe$")

  ) %>%

  select(
    migration_status,
    variable,
    statistic,
    value
  )

# #############################################################################
# Export summary table
# #############################################################################

write_csv(
  migration_coding_summary_long,
  output_file
)