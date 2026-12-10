# #############################################################################
# Conflicting migration information among non-migrants in OpenSAFELY-TPP
# - Author: Yamina Boukari
# - Bennett Institute for Applied Data Science, University of Oxford, 2026
# #############################################################################

# This script explores conflicting migration information among individuals
# classified as non-migrants because of a recorded UK country of birth,
# despite having other recorded migration-related codes.

# Specifically, this script quantifies:
#   1) the number of non-migrants with a UK country of birth and other
#      migration-related codes
#   2) the types of migration-related codes recorded among these individuals
#   3) the proportion of all non-migrants with this information
#   4) the proportion of non-migrants with a recorded UK country of birth
#      with this information

# Load packages

library(dplyr)
library(tidyr)
library(readr)
library(arrow)
library(here)
library(fs)

# Create output directory

output_dir <- here::here("output", "tables")
fs::dir_create(output_dir)

output_file <- "output/tables/non_migrant_conflicting_information.csv"

# Define rounding function for disclosure control

## retain counts of zero, suppress counts between 1 and 7,
## and round counts greater than 7 to the nearest 5

rounding <- function(vars) {
  case_when(vars == 0 ~ 0,
            vars > 7 ~ round(vars / 5) * 5)
}

# Import dataset

cohort_file <- "output/cohorts/full_study_cohort.arrow"

data <- read_feather(cohort_file) %>%
  mutate(
    across(
      where(is.ordered),
      ~ factor(as.character(.x))
    )
  )

# Restrict to individuals classified as non-migrants

non_migrants <- data %>%
  filter(mig_status_3_cat_withdoe == "Non-migrant")

# Define denominators

## total number of individuals classified as non-migrants
n_non_migrants <- nrow(non_migrants)

## total number of non-migrants with a recorded UK country of birth
n_uk_born <- sum(non_migrants$born_in_uk)

# Summarise conflicting migration information

conflict_summary <- non_migrants %>%

  # Number of individuals with UK country of birth and each type
  # of migration-related information
  summarise(
    across(
      starts_with("uk_birth_"),
      ~ sum(.x)
    )
  ) %>%

  # Reshape data so that each indicator is presented in a separate row
  pivot_longer(
    cols = everything(),
    names_to = "indicator",
    values_to = "n"
  ) %>%

  # Add denominators
  mutate(
    total_non_migrants = n_non_migrants,
    total_uk_born = n_uk_born
  ) %>%

  # Apply rounding and small number suppression to all counts,
  # including the denominators, before calculating percentages
  mutate(
    across(
      c(n, total_non_migrants, total_uk_born),
      rounding
    )
  ) %>%

  # Calculate percentages using rounded counts and denominators:
  #   1) all individuals classified as non-migrants
  #   2) non-migrants with a recorded UK country of birth
  #
  # Percentages are suppressed where the numerator or denominator
  # has been suppressed, or where the denominator is zero
  mutate(
    pct_non_migrants = round(
      100 * n / na_if(total_non_migrants, 0), 2
    ),
    pct_uk_born = round(
      100 * n / na_if(total_uk_born, 0), 2
    )
  )

# Note:
# Migration indicators are not mutually exclusive. Individuals may have
# more than one type of migration-related code and therefore contribute
# to multiple rows in the summary table.
#
# The presence of other migration-related codes alongside a UK country
# of birth does not necessarily indicate incorrect classification.
# This analysis assesses the impact of prioritising recorded UK country
# of birth over other migration-related indicators.
#
# All counts and denominators are rounded or suppressed before
# calculating percentages for disclosure control.

# Export summary table

write_csv(
  conflict_summary,
  output_file
)