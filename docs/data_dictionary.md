# Data dictionary

Database `HospitalAnalytics`, schema `hosp` (clean tables) and `rpt` (views).
Row counts are after loading the original Maven files. Money is in USD. Timestamps are UTC, as in the source.

## hosp.encounters  (`encounters.csv`, 27,891 rows)

| Column | Type | Description |
|---|---|---|
| encounter_id | CHAR(36) PK | Encounter |
| start_ts / stop_ts | DATETIME2(0) | Start and end (UTC); CHECK stop ≥ start |
| patient_id | CHAR(36) FK | Patient |
| organization_id | CHAR(36) FK | Hospital (one organization in this data) |
| payer_id | CHAR(36) FK | Payer for this encounter |
| encounter_class | VARCHAR(12) | ambulatory, outpatient, wellness, urgentcare, emergency, inpatient |
| code / description | VARCHAR | Encounter type (SNOMED-CT) |
| base_encounter_cost | DECIMAL(12,2) | Base cost, excluding line items |
| total_claim_cost | DECIMAL(12,2) | Total claim, including all line items |
| payer_coverage | DECIMAL(12,2) | Amount covered by the payer; CHECK 0 ≤ coverage ≤ claim |
| reason_code / reason_description | VARCHAR | Diagnosis that motivated the encounter (SNOMED-CT); NULL for 70% of encounters |

## hosp.procedures  (`procedures.csv`, 47,701 rows)

| Column | Type | Description |
|---|---|---|
| procedure_id | INT IDENTITY PK | Surrogate key (the source has no ID), assigned in time order |
| start_ts / stop_ts | DATETIME2(0) | Procedure times (UTC) |
| patient_id | CHAR(36) FK | Patient |
| encounter_id | CHAR(36) FK | Encounter in which the procedure was performed |
| code / description | VARCHAR | Procedure (SNOMED-CT) |
| base_cost | DECIMAL(12,2) | Line-item cost |
| reason_code / reason_description | VARCHAR | Diagnosis behind the procedure; often NULL |

## hosp.patients  (`patients.csv`, 974 rows)

| Column | Type | Description |
|---|---|---|
| patient_id | CHAR(36) PK | Patient |
| birth_date / death_date | DATE | death_date NULL for living patients (154 deaths) |
| prefix, first_name, last_name, suffix, maiden_name | NVARCHAR | Synthetic names, never shown in the analysis |
| marital_status | CHAR(1) | M or S |
| race / ethnicity | VARCHAR | As recorded |
| gender | CHAR(1) | M or F |
| birthplace, address, city, state, county, zip | NVARCHAR | Synthetic address; zip NULL for 142 patients |
| latitude / longitude | DECIMAL(9,6) | Rounded to 6 decimals |

## hosp.payers  (`payers.csv`, 10 rows)

| Column | Type | Description |
|---|---|---|
| payer_id | CHAR(36) PK | Payer |
| payer_name | VARCHAR(50) UNIQUE | Medicare, Medicaid, Dual Eligible, Humana, Blue Cross Blue Shield, UnitedHealthcare, Aetna, Cigna Health, Anthem, NO_INSURANCE |
| payer_category | VARCHAR(12) | government, private or uninsured (derived in script 04) |
| address, city, state_headquartered, zip, phone | VARCHAR | NULL for NO_INSURANCE |

## hosp.organizations  (`organizations.csv`, 1 row)
Massachusetts General Hospital, 55 Fruit Street, Boston MA 02114.

---

## rpt.vw_encounters (one row per encounter)

| Column | Description |
|---|---|
| encounter_date, encounter_year, encounter_quarter, encounter_month | Calendar fields from start_ts |
| payer_name, payer_category | Payer of the encounter |
| gender, age_at_encounter, age_group | Patient at the time of the encounter; groups 18-34, 35-49, 50-64, 65-79, 80+ |
| duration_hours, is_over_24h | Encounter length |
| total_claim_cost, payer_coverage, uncovered_cost, is_zero_coverage | Money |
| procedure_count, procedure_cost | Linked procedures |
| is_after_death | 1 when the encounter is dated after the patient's death |

## rpt.vw_inpatient_stays (one row per inpatient stay, 1,135 rows)
admit_ts, discharge_ts, discharge_year, length_of_stay_days, days_since_prev_discharge, **is_readmission_30d** (this stay started within 30 days after the previous discharge), **followed_by_readmission_30d** (a new stay started within 30 days after this discharge). Overlapping stays are not counted as readmissions.

## rpt.vw_patient_summary (one row per patient)
gender, birth_date, death_date, is_deceased, age (at death, or at the last date in the data), main_payer (payer of most encounters), encounters, inpatient_stays, emergency_visits, readmissions_30d, procedures, procedure_cost, total_claim_cost, payer_coverage, uncovered_cost.

## rpt.vw_procedures_enriched (one row per procedure)
Procedure with its encounter class, year, month, payer and payer category.

## rpt.vw_monthly_kpis (month × encounter class × payer category, 2,234 rows)
encounters, zero_coverage_encounters, encounters_over_24h, total_claim_cost, payer_coverage, uncovered_cost, procedures, procedure_cost. Use this view for dashboard KPI cards and trends.
