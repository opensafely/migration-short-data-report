###################################################
# This script describes the combinations of migration-related codes
# and the number of individuals with each migration-related indicator
#
# Author: Yamina Boukari
#   Bennett Institute for Applied Data Science
#   University of Oxford, 2026
#
###################################################

library(tidyverse)
library(lubridate)
library(here)
library(arrow)
library(skimr)
library(fs)

# Create output directory

output_dir <- here::here("output", "tables")
fs::dir_create(output_dir)

# Define input and output files

cohort_file <- "output/cohorts/full_study_cohort.arrow"

output_combinations <- "output/tables/migration_code_combinations_summary.csv"
output_indicators <- "output/tables/migration_indicator_summary.csv"

# Import data

cohort <- read_feather(cohort_file) %>%
  mutate(
    across(
      where(is.ordered),
      ~ factor(as.character(.x))
    )
  )

# Rounding function taken from:
# https://github.com/opensafely/death-report/blob/main/analysis/Table_DoD.R
# (accessed 19/01/26)

rounding <- function(vars) {
  case_when(vars == 0 ~ 0,
            vars > 7 ~ round(vars / 5) * 5)
}

# Define migration-related indicators

migration_indicators <- c(
  "not_born_in_uk",
  "immig_status_excl_refugee_asylum",
  "refugee_asylum_status",
  "english_not_main_language",
  "interpreter_required",
  "trafficking",
  "date_of_uk_entry"
)

# 1) Number of individuals with each combination of migration-related codes

## each individual contributes to one mutually exclusive combination

migration_code_combinations_summary <- cohort %>%
  rowwise() %>%
  mutate(
    migrant_concat = paste(
      migration_indicators[c_across(all_of(migration_indicators))],
      collapse = "; "
    ),
    migrant_concat = if_else(
      migrant_concat == "",
      "no_migration_codes",
      migrant_concat
    )
  ) %>%
  ungroup() %>%
  group_by(migrant_concat) %>%
  summarise(
    total = rounding(n()),
    .groups = "drop"
  )

# 2) Number of individuals with each migration-related indicator

## irrespective of whether other migration-related codes are recorded
## individuals may therefore contribute to more than one indicator

migration_indicator_summary <- cohort %>%
  summarise(
    across(
      all_of(migration_indicators),
      ~ rounding(sum(.x))
    )
  ) %>%
  pivot_longer(
    cols = everything(),
    names_to = "indicator",
    values_to = "total"
  )

# Export summary tables

write_csv(
  migration_code_combinations_summary,
  path = output_combinations
)

write_csv(
  migration_indicator_summary,
  path = output_indicators
)