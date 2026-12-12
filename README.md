# Hospital Analytics with SQL Server: Utilization, Cost, Coverage & Readmissions

End-to-end SQL project on **27,891 encounters and 47,701 procedures of 974 patients** at Massachusetts General Hospital, 2011–2022 (synthetic patient records generated with Synthea).
The project answers the questions a healthcare data analyst is asked: who uses the hospital and how, what it costs, who pays and who doesn't, which patients drive the cost, and how often inpatients come back within 30 days. Everything is built in **T-SQL**: import, cleaning, data quality checks, reporting views and 20 analysis queries.

**Author:** Faza Al-Farabi, Statistics, Universitas Syiah Kuala · fazaalfarabi2207@gmail.com · [LinkedIn](https://www.linkedin.com/in/faza-al-farabi-4537a4393)

**Tools:** Microsoft SQL Server 2017+ · SQL Server Management Studio (SSMS) · T-SQL · Apache ECharts (dashboard)

---

## Interactive dashboard

**[Open the live dashboard →](https://fazaalfarabi2207-droid.github.io/hospital-analytics-sql/)**

[![Hospital dashboard](images/dashboard/dashboard_cost.png)](https://fazaalfarabi2207-droid.github.io/hospital-analytics-sql/)

Three pages built on the project's reporting views: **Cost & coverage** (covered vs uncovered cost by payer, who carries the cost, cost by year, mean vs median claim, top reasons for care), **Utilization** (encounters by class and year, age groups, care mix by age, costliest procedures) and **Patients & readmissions** (cost by patient decile, 30-day readmission rate by year, readmission concentration, deaths per year). Filter by years, encounter class, payer type and age group, switch any card between chart and table, and use light or dark mode. Every card subtitle is recalculated for the current filter.

<details>
<summary>More screenshots</summary>

![Utilization](images/dashboard/dashboard_util.png)

![Patients & readmissions](images/dashboard/dashboard_patients.png)

![Dark mode](images/dashboard/dashboard_cost_dark.png)

</details>

The dashboard is a static page in [`docs/`](docs/index.html) (HTML, CSS and [Apache ECharts](https://echarts.apache.org/)), published with GitHub Pages. Its data file holds pre-aggregated tables built with the same definitions as the reporting views in `sql/06`, so every headline number matches the SQL analysis.

## Business questions

| Area | Questions answered |
|---|---|
| Utilization | How many encounters per year, of which types? How long do they last? What brings patients in? |
| Cost & coverage | How much is claimed, and how much do payers cover? How many encounters get no coverage at all? Which procedures are most frequent and most expensive? |
| Patients | How many patients are seen each quarter? Which age groups use the most care? How concentrated is cost? |
| Readmissions & outcomes | What is the 30-day readmission rate and who drives it? Which conditions cost the most? At what age do patients die? |

## Key findings

> Figures come from the queries in `sql/07`–`sql/10`. Money is in USD. Yearly trends use the 11 complete years 2011–2021.

**1. Only 30.6% of the $101.5M claimed was covered by a payer.**
Across 27,891 encounters, payers covered **$31.1M** of **$101.5M** in claims, leaving **$70.4M** uncovered. Almost half of all encounters (**48.7%**) received zero coverage.

**2. Uninsured patients account for 70% of the uncovered cost.**
Encounters without insurance make up 31.6% of visits but **$49.3M** of claims. Their average claim is also high: **$5,593**, against $2,168 for Medicare. Government payers cover most of what they are billed (Medicaid 94%, Dual Eligible 89%, Medicare 78%). Among private payers, only Blue Cross Blue Shield covers a meaningful share (69%). Humana, Aetna, UnitedHealthcare, Cigna and Anthem cover less than 0.2% of their claims, which is almost certainly a simulation artefact of the synthetic data (see *Limitations*).

![Coverage by payer](images/coverage_by_payer.png)
![Covered vs uncovered](images/covered_vs_uncovered.png)

**3. The costliest 10% of patients generate 70% of all claim cost.**
The 98 highest-cost patients account for **$71.6M (70.5%)** of claims, and the top 20% for **84.1%**. All of the ten costliest patients were mainly uninsured. The single highest-cost patient generated **$9.9M** across 447 encounters, 172 of them emergency visits.

![Cost concentration](images/cost_concentration.png)

**4. 30-day readmissions are frequent but concentrated in a few patients.**
Of 1,135 inpatient discharges, **409 (36.0%)** were followed by a new admission within 30 days. All of these readmissions come from **29 patients**, and the ten most frequent alone account for **78%** of them. The rate peaked at **65.9% in 2019** and fell to **5.4% in 2021**. A broader definition gives a very different picture: 772 of 974 patients had *some* encounter within 30 days of a previous one. Defining "readmission" precisely matters.

![Readmission rate](images/readmission_rate.png)

**5. Older patients dominate utilization; pregnancy dominates cost by condition.**
Patients aged 80+ account for **49.5%** of encounters and 42% of claim cost. Among recorded reasons, normal pregnancy is the most expensive condition: **$20.9M** across 95 patients, 64% of it uncovered. COVID-19 and sepsis encounters are rare but very costly ($47k and $161k per encounter on average).

**6. Utilization is stable, with two explained spikes.**
Yearly encounters settled at about 2,200–2,500. February 2014 had 850 extra ambulatory procedure visits in a single month. In 2021, **1,001 vaccination visits** pushed outpatient encounters to 40% of the year's total. The data does not name the vaccine, but the timing matches the COVID-19 vaccination campaign. Ambulatory care is the largest class (45% of encounters, 36% of cost). Urgent care is only 13% of visits but **23% of cost**, because a small number of very expensive cases lifts its average claim to $6,369, while its median is only $143.

![Encounters per year](images/encounters_per_year.png)

## Recommendations

1. **Target uncovered care first.** Financial counselling and insurance enrolment support for the uninsured would address the largest single block of unpaid claims ($49M). The top 10% of patients are a natural starting list.
2. **Set up a care-management program for frequent readmitters.** Readmissions are not spread across the population: 29 patients generate all of them. Discharge follow-up calls and post-discharge clinic slots for this group would have the largest effect.
3. **Audit payer reimbursement.** Five private payers reimbursed less than 0.2% of claims. In a real hospital, that pattern would be a reason to audit contracts and denied claims immediately.
4. **Monitor the right metrics.** Report medians alongside averages for claim cost and duration, and report readmissions with a documented definition, because the averages and the loose definitions here give misleading answers.

### Limitations
The data is **synthetic** (Synthea): realistic in structure, but some patterns are generator artefacts rather than real-world behaviour. These include near-zero coverage by several private insurers, inpatient stays of exactly 24 hours, and procedure timestamps outside their encounter window (all documented in the data quality report). The findings show the method; they are not clinical or financial conclusions about a real hospital.

---

## Data model

```mermaid
erDiagram
    PATIENTS ||--o{ ENCOUNTERS : "has"
    PAYERS ||--o{ ENCOUNTERS : "pays"
    ORGANIZATIONS ||--o{ ENCOUNTERS : "hosts"
    ENCOUNTERS ||--o{ PROCEDURES : "includes"
    PATIENTS ||--o{ PROCEDURES : "undergoes"

    PATIENTS {
        char patient_id PK
        date birth_date
        date death_date
        char gender
        varchar county
    }
    ENCOUNTERS {
        char encounter_id PK
        char patient_id FK
        char payer_id FK
        char organization_id FK
        datetime2 start_ts
        datetime2 stop_ts
        varchar encounter_class
        varchar reason_description
        decimal total_claim_cost
        decimal payer_coverage
    }
    PROCEDURES {
        int procedure_id PK
        char encounter_id FK
        char patient_id FK
        varchar code
        varchar description
        decimal base_cost
    }
    PAYERS {
        char payer_id PK
        varchar payer_name
        varchar payer_category
    }
    ORGANIZATIONS {
        char organization_id PK
        varchar name
        varchar city
    }
```

Full column descriptions are in [`docs/data_dictionary.md`](docs/data_dictionary.md).

## Pipeline

| Step | Script | What it does |
|---|---|---|
| 0 | `00_create_database.sql` | Version check, database `HospitalAnalytics`, schemas `stg` / `hosp` / `rpt` |
| 1 | `01_create_staging_tables.sql` | Text-only staging tables that mirror each CSV |
| 2 | `02_load_staging.sql` | `BULK INSERT` of 5 files with a row-count check per file |
| 3 | `03_create_clean_tables.sql` | Typed tables, PK/FK/UNIQUE/CHECK constraints (e.g. coverage ≤ claim), IDENTITY key, indexes |
| 4 | `04_transform_load.sql` | ISO-8601 UTC parsing, cleaning, payer categories, one transaction |
| 5 | `05_data_quality_checks.sql` | 11 reconciliation checks and 18 integrity/logic checks |
| 6 | `06_create_views.sql` | Encounter, inpatient-stay, patient, procedure and monthly KPI views |
| 7–10 | `07`–`10_analysis_*.sql` | 20 business questions |

## Data quality highlights

Every row loads, and claim, coverage and procedure costs reconcile to the cent. The checks found and documented:
- **3 encounters dated after the patient's death** (flagged, status REVIEW). 50 more are death certifications, which are expected after death.
- 13 encounters that last longer than 30 days, the longest 1,872 days. Duration statistics therefore use the median.
- 28,849 procedures timestamped outside their encounter's window, a generator artefact. Procedures are always linked by `encounter_id`, never by time.
- 143 overlapping inpatient stays, which are excluded from the readmission logic.
- Claims that do not equal base cost plus procedure costs, because claims also contain line items that are not in the data.

Full report: [`docs/data_quality_report.md`](docs/data_quality_report.md)

## SQL techniques demonstrated

| Technique | Where |
|---|---|
| Staging → clean ELT, `BULK INSERT`, dynamic SQL, `TRY…CATCH`, transactions, `TRUNCATE` to reset `IDENTITY` | 02, 04 |
| CHECK constraints for business rules, IDENTITY surrogate key, covering indexes | 03 |
| ISO-8601 parsing (`TRY_CONVERT` style 127), exact age calculation with `DATEADD`/`DATEDIFF` | 04, 06 |
| `LAG` / `LEAD` to build 30-day readmission flags | 06, 10 |
| `GROUPING SETS` with `GROUPING()` for subtotals | 08 |
| `PERCENTILE_CONT` medians next to averages | 07, 08, 10 |
| `NTILE` deciles and cumulative share (cost concentration) | 09 |
| Window functions: `RANK`, `DENSE_RANK`, `ROW_NUMBER`, running totals, `SUM() OVER (PARTITION BY …)` | 07–10 |
| Pivot with conditional aggregation, anonymised patient references | 07–10 |

## Dashboard-ready views

| View | Grain | Use |
|---|---|---|
| `rpt.vw_monthly_kpis` | month × encounter class × payer category | KPI cards, trends, slicers |
| `rpt.vw_encounters` | one row per encounter | utilization, cost and coverage analysis |
| `rpt.vw_inpatient_stays` | one row per inpatient stay | readmission tracking |
| `rpt.vw_patient_summary` | one row per patient | cost concentration, high-risk patients |
| `rpt.vw_procedures_enriched` | one row per procedure | procedure volume and cost |

## Repository structure

```
hospital-analytics-sql/
├── README.md
├── HOW_TO_RUN.md              step-by-step guide (Bahasa Indonesia)
├── sql/                       00 → 10, run in order
├── docs/
│   ├── index.html             interactive dashboard (GitHub Pages)
│   ├── assets/                dashboard code, styles and pre-aggregated data
│   ├── preview.png            link-preview image
│   ├── data_dictionary.md
│   └── data_quality_report.md
├── images/                    charts used in this README (dashboard/ = dashboard screenshots)
└── data/README.md             where to download the CSV files (not committed)
```

## How to run

1. Download the dataset: [Maven Analytics – Hospital Patient Records](https://mavenanalytics.io/data-playground/hospital-patient-records).
2. Copy the 5 data CSV files to `C:\hospital_data\`, or edit `@DataPath` in `sql/02_load_staging.sql`.
3. Run the scripts in SSMS in order from `00` to `10`.

Details, expected results for every step and troubleshooting are in [`HOW_TO_RUN.md`](HOW_TO_RUN.md).

## Dataset

*Hospital Patient Records*, a free sample dataset from the Maven Analytics Data Playground. It contains synthetic data on about 1,000 patients of Massachusetts General Hospital, generated with Synthea (Walonoski et al., *JAMIA* 25(3), 2018, [doi:10.1093/jamia/ocx079](https://doi.org/10.1093/jamia/ocx079)). No real patients are represented. The CSV files are not included in this repository.
