
from ehrql import case, when
from ehrql.tables.tpp import clinical_events, patients
import codelists

migrant_flags = {
    "any_migrant": codelists.all_migrant_codes,
    "born_in_uk": codelists.uk_cob_codes,
    "not_born_in_uk": codelists.cob_migrant_codes,
    "immig_status_excl_refugee_asylum": codelists.immigra_status_excl_ref_and_asylum_codes,
    "refugee_asylum_status": codelists.asylum_refugee_migrant_codes,
    "english_not_main_language": codelists.english_not_main_language_excl_interpreter_migrant_codes,
    "interpreter_required": codelists.interpreter_migrant_codes,
    "trafficking": codelists.trafficking_codes,
    "british_ethnicities": codelists.british_ethnicities_codes,
    "date_of_uk_entry": codelists.date_of_uk_entry
}


def build_migrant_indicators(date, date_of_death):

    return {
        name: (
            clinical_events
            .where(clinical_events.snomedct_code.is_in(codes))
            .where(clinical_events.date.is_on_or_between(patients.date_of_birth, date))
            .where((clinical_events.date.is_on_or_before(date_of_death)) | (date_of_death.is_null()))
            .exists_for_patient()
        )
        for name, codes in migrant_flags.items()
    }

def build_mig_status_3_cat_withdoe(migrant_indicators):
    """
    Classify patients into three migration status categories
    based on recorded migration-related SNOMED CT codes.

    Migrant:
        At least one migration-related code or date of UK
        entry code, and no recorded UK country of birth code.

    Non-migrant:
        At least one UK country of birth code, or at least
        one British ethnicity code in the absence of both
        migration-related codes and date of UK entry codes.

    Unknown:
        No recorded evidence meeting either the migrant
        or non-migrant classification criteria.

    Classification hierarchy:
        UK country of birth takes precedence over all
        other migration indicators. Migration-related
        codes and date of UK entry codes take precedence
        over British ethnicity.

    Classification is based on recorded evidence and does
    not necessarily reflect an individual's true migration
    status.

    """
    migrant = migrant_indicators["any_migrant"]
    date_of_uk_entry = migrant_indicators["date_of_uk_entry"]
    born_in_uk = migrant_indicators["born_in_uk"]
    british_ethnicities = migrant_indicators["british_ethnicities"]

    migration_evidence = migrant | date_of_uk_entry

    migrant_cond = migration_evidence & ~born_in_uk

    non_migrant_cond = born_in_uk | (british_ethnicities & ~migration_evidence)

    return case(
        when(migrant_cond).then("Migrant"),
        when(non_migrant_cond).then("Non-migrant"),
        otherwise="Unknown"
    )

