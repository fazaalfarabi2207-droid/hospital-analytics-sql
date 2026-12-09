# Data quality report

Produced by `sql/05_data_quality_checks.sql` on the original Maven files.

## 1. Load reconciliation — all PASS

| Check | Staging | Clean |
|---|---:|---:|
| organizations | 1 | 1 |
| payers | 10 | 10 |
| patients | 974 | 974 |
| encounters | 27,891 | 27,891 |
| procedures | 47,701 | 47,701 |
| non-empty death dates | 154 | 154 |
| non-empty patient zip codes | 832 | 832 |
| non-empty encounter reason codes | 8,350 | 8,350 |
| total claim cost (cents) | 10,151,437,552 | 10,151,437,552 |
| payer coverage (cents) | 3,109,750,699 | 3,109,750,699 |
| procedure base cost (cents) | 10,551,771,100 | 10,551,771,100 |

## 2. Integrity and logic checks

| ID | Check | Result | Status | Handling |
|---|---|---:|---|---|
| K01 | Procedure patient differs from encounter patient | 0 | PASS | – |
| K02 | Exact duplicate procedure rows | 0 | PASS | – |
| K03 | Patients without any encounter | 0 | PASS | – |
| T01 | Encounters before the patient's birth | 0 | PASS | – |
| T02 | Death certification encounters after death | 50 | INFO | Expected |
| T03 | **Other encounters after the patient's death** | **3** | **REVIEW** | Kept, flagged `is_after_death = 1` |
| T04 | Encounters longer than 24 hours | 75 | INFO | Mostly inpatient |
| T05 | Encounters longer than 30 days (max 1,872 days) | 13 | INFO | Medians used for duration |
| T06 | Procedures timestamped outside their encounter window | 28,849 | INFO | Generator artefact; linked by `encounter_id` |
| T07 | Overlapping inpatient stays | 143 | INFO | Not counted as readmissions |
| M01 | Encounters with total claim cost 0 | 89 | INFO | Death certifications, hospice admissions |
| M02 | Encounters with zero payer coverage | 13,586 | INFO | Analysed in Q7 |
| M03 | Claims ≠ base cost + linked procedure costs | 19,309 | INFO | Claims include line items not in the data |
| M04 | Coverage above claim cost | 0 | PASS | Also a CHECK constraint |
| P01 | Patients without zip code | 142 | INFO | Not used |
| P02 | Patients without marital status | 1 | INFO | Kept |
| P03 | Patients with a death date | 154 | INFO | Analysed in Q20 |
| P04 | Patients who used more than one payer | 462 | INFO | Payer analysed per encounter |

## 3. Cleaning rules (script 04)

| Rule | Description |
|---|---|
| R1 | Remove CR/LF, trim spaces, empty string → NULL |
| R2 | ISO-8601 UTC timestamps parsed with style 127 and kept in UTC; dates parsed with style 23 |
| R3 | Money as DECIMAL(12,2) USD |
| R4 | Coordinates rounded to 6 decimals |
| R5 | payer_category: Medicare / Medicaid / Dual Eligible → government; NO_INSURANCE → uninsured; others → private |
| R6 | Encounter class lower case, gender and marital status upper case |

## 4. Known characteristics of the synthetic data

- **Private payer coverage.** Five private insurers cover less than 0.2% of their claims, while Blue Cross Blue Shield covers 69%. This is treated as a property of the generator, not as a real reimbursement pattern.
- **Inpatient stays** typically last exactly 24 hours, so the median length of stay is 1.0 day.
- **February 2014** contains 850 ambulatory "patient encounter procedure" visits, about four times a normal month. This one burst explains both the 2014 peak in the yearly trend and the February peak in the seasonality query (Q6).

## 5. Analysis period

Encounters run from 2011-01-02 to 2022-02-05. Yearly trends use the **11 complete years 2011–2021**. Totals and non-trend queries use all data.
