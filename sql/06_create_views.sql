/* =============================================================================
   Script 06 : Reporting views (schema rpt)
   -----------------------------------------------------------------------------
   rpt.vw_encounters           one row per encounter (main analysis table)
   rpt.vw_inpatient_stays      one row per inpatient stay, with readmission flags
   rpt.vw_patient_summary      one row per patient
   rpt.vw_procedures_enriched  one row per procedure, with encounter context
   rpt.vw_monthly_kpis         month x encounter class x payer category
                               (compact table for dashboards)

   Definitions used everywhere
   - Claim cost       : encounters.total_claim_cost (all line items).
   - Covered          : encounters.payer_coverage.
   - Uncovered cost   : claim cost - covered (paid by the patient or unpaid).
   - Coverage rate    : covered / claim cost.
   - Age              : completed years at the encounter date.
   - 30-day readmission: a new inpatient admission that starts after the
     previous inpatient discharge and within 30 days of it. Overlapping
     stays are not counted. Readmission rate = discharges followed by a
     readmission / all inpatient discharges.
   - Timestamps are UTC, as in the source data.
============================================================================= */

USE HospitalAnalytics;
GO

/* ---------------------------------------------------------------------------
   rpt.vw_encounters
--------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_encounters
AS
WITH proc_agg AS (
    SELECT encounter_id, COUNT(*) AS procedure_count, SUM(base_cost) AS procedure_cost
    FROM hosp.procedures
    GROUP BY encounter_id
),
base AS (
    SELECT e.*,
           p.gender,
           p.birth_date,
           p.death_date,
           pay.payer_name,
           pay.payer_category,
           DATEDIFF(YEAR, p.birth_date, CAST(e.start_ts AS DATE))
             - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, p.birth_date, CAST(e.start_ts AS DATE)), p.birth_date)
                         > CAST(e.start_ts AS DATE) THEN 1 ELSE 0 END AS age_at_encounter,
           COALESCE(pr.procedure_count, 0) AS procedure_count,
           COALESCE(pr.procedure_cost, 0)  AS procedure_cost
    FROM hosp.encounters e
    JOIN hosp.patients p     ON p.patient_id = e.patient_id
    JOIN hosp.payers pay     ON pay.payer_id = e.payer_id
    LEFT JOIN proc_agg pr    ON pr.encounter_id = e.encounter_id
)
SELECT
    encounter_id,
    patient_id,
    start_ts,
    stop_ts,
    CAST(start_ts AS DATE)                                       AS encounter_date,
    YEAR(start_ts)                                               AS encounter_year,
    DATEPART(QUARTER, start_ts)                                  AS encounter_quarter,
    DATEFROMPARTS(YEAR(start_ts), MONTH(start_ts), 1)            AS encounter_month,
    encounter_class,
    code,
    description,
    reason_code,
    reason_description,
    payer_name,
    payer_category,
    gender,
    age_at_encounter,
    CASE WHEN age_at_encounter < 35 THEN '18-34'
         WHEN age_at_encounter < 50 THEN '35-49'
         WHEN age_at_encounter < 65 THEN '50-64'
         WHEN age_at_encounter < 80 THEN '65-79'
         ELSE '80+' END                                          AS age_group,
    CAST(DATEDIFF(MINUTE, start_ts, stop_ts) / 60.0 AS DECIMAL(12,2)) AS duration_hours,
    CASE WHEN DATEDIFF(MINUTE, start_ts, stop_ts) > 24 * 60 THEN 1 ELSE 0 END AS is_over_24h,
    base_encounter_cost,
    total_claim_cost,
    payer_coverage,
    total_claim_cost - payer_coverage                            AS uncovered_cost,
    CASE WHEN payer_coverage = 0 THEN 1 ELSE 0 END               AS is_zero_coverage,
    procedure_count,
    procedure_cost,
    CASE WHEN death_date IS NOT NULL AND CAST(start_ts AS DATE) > death_date
         THEN 1 ELSE 0 END                                       AS is_after_death
FROM base;
GO

/* ---------------------------------------------------------------------------
   rpt.vw_inpatient_stays
--------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_inpatient_stays
AS
WITH s AS (
    SELECT e.encounter_id,
           e.patient_id,
           e.start_ts                                             AS admit_ts,
           e.stop_ts                                              AS discharge_ts,
           e.description,
           e.reason_description,
           e.total_claim_cost,
           e.payer_coverage,
           LAG(e.stop_ts)   OVER (PARTITION BY e.patient_id ORDER BY e.start_ts, e.encounter_id) AS prev_discharge_ts,
           LEAD(e.start_ts) OVER (PARTITION BY e.patient_id ORDER BY e.start_ts, e.encounter_id) AS next_admit_ts
    FROM hosp.encounters e
    WHERE e.encounter_class = 'inpatient'
)
SELECT
    encounter_id,
    patient_id,
    admit_ts,
    discharge_ts,
    YEAR(discharge_ts)                                                   AS discharge_year,
    description,
    reason_description,
    total_claim_cost,
    payer_coverage,
    CAST(DATEDIFF(MINUTE, admit_ts, discharge_ts) / 1440.0 AS DECIMAL(10,2)) AS length_of_stay_days,
    prev_discharge_ts,
    CASE WHEN prev_discharge_ts IS NOT NULL AND admit_ts >= prev_discharge_ts
         THEN DATEDIFF(DAY, prev_discharge_ts, admit_ts) END             AS days_since_prev_discharge,
    CASE WHEN prev_discharge_ts IS NOT NULL
          AND admit_ts >= prev_discharge_ts
          AND admit_ts <= DATEADD(DAY, 30, prev_discharge_ts)
         THEN 1 ELSE 0 END                                               AS is_readmission_30d,
    CASE WHEN next_admit_ts IS NOT NULL
          AND next_admit_ts >= discharge_ts
          AND next_admit_ts <= DATEADD(DAY, 30, discharge_ts)
         THEN 1 ELSE 0 END                                               AS followed_by_readmission_30d
FROM s;
GO

/* ---------------------------------------------------------------------------
   rpt.vw_patient_summary
   Age is measured at death, or at the last date in the data for living
   patients.
--------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_patient_summary
AS
WITH data_end AS (
    SELECT CAST(MAX(stop_ts) AS DATE) AS end_date FROM hosp.encounters
),
enc AS (
    SELECT patient_id,
           COUNT(*)                                                         AS encounters,
           MIN(start_ts)                                                    AS first_encounter_ts,
           MAX(start_ts)                                                    AS last_encounter_ts,
           SUM(total_claim_cost)                                            AS total_claim_cost,
           SUM(payer_coverage)                                              AS payer_coverage,
           SUM(CASE WHEN encounter_class = 'inpatient' THEN 1 ELSE 0 END)   AS inpatient_stays,
           SUM(CASE WHEN encounter_class = 'emergency' THEN 1 ELSE 0 END)   AS emergency_visits
    FROM hosp.encounters
    GROUP BY patient_id
),
readm AS (
    SELECT patient_id, SUM(is_readmission_30d) AS readmissions_30d
    FROM rpt.vw_inpatient_stays
    GROUP BY patient_id
),
main_payer AS (                       -- payer used for most of the patient's encounters
    SELECT patient_id, payer_id,
           ROW_NUMBER() OVER (PARTITION BY patient_id ORDER BY COUNT(*) DESC, MAX(start_ts) DESC) AS rn
    FROM hosp.encounters
    GROUP BY patient_id, payer_id
),
procs AS (
    SELECT patient_id, COUNT(*) AS procedures, SUM(base_cost) AS procedure_cost
    FROM hosp.procedures
    GROUP BY patient_id
),
base AS (
    SELECT p.patient_id,
           p.gender,
           p.birth_date,
           p.death_date,
           p.county,
           COALESCE(p.death_date, d.end_date) AS age_reference_date
    FROM hosp.patients p
    CROSS JOIN data_end d
)
SELECT
    b.patient_id,
    b.gender,
    b.birth_date,
    b.death_date,
    CASE WHEN b.death_date IS NULL THEN 0 ELSE 1 END                          AS is_deceased,
    DATEDIFF(YEAR, b.birth_date, b.age_reference_date)
      - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, b.birth_date, b.age_reference_date), b.birth_date)
                  > b.age_reference_date THEN 1 ELSE 0 END                    AS age,
    b.county,
    pay.payer_name                                                            AS main_payer,
    pay.payer_category                                                        AS main_payer_category,
    e.encounters,
    e.first_encounter_ts,
    e.last_encounter_ts,
    e.inpatient_stays,
    e.emergency_visits,
    COALESCE(r.readmissions_30d, 0)                                           AS readmissions_30d,
    COALESCE(pr.procedures, 0)                                                AS procedures,
    COALESCE(pr.procedure_cost, 0)                                            AS procedure_cost,
    e.total_claim_cost,
    e.payer_coverage,
    e.total_claim_cost - e.payer_coverage                                     AS uncovered_cost
FROM base b
JOIN enc e               ON e.patient_id = b.patient_id
LEFT JOIN readm r        ON r.patient_id = b.patient_id
LEFT JOIN main_payer mp  ON mp.patient_id = b.patient_id AND mp.rn = 1
LEFT JOIN hosp.payers pay ON pay.payer_id = mp.payer_id
LEFT JOIN procs pr       ON pr.patient_id = b.patient_id;
GO

/* ---------------------------------------------------------------------------
   rpt.vw_procedures_enriched
--------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_procedures_enriched
AS
SELECT
    p.procedure_id,
    p.encounter_id,
    p.patient_id,
    p.code,
    p.description,
    p.base_cost,
    p.reason_description,
    e.encounter_class,
    YEAR(e.start_ts)                                     AS encounter_year,
    DATEFROMPARTS(YEAR(e.start_ts), MONTH(e.start_ts), 1) AS encounter_month,
    pay.payer_name,
    pay.payer_category
FROM hosp.procedures p
JOIN hosp.encounters e ON e.encounter_id = p.encounter_id
JOIN hosp.payers pay   ON pay.payer_id = e.payer_id;
GO

/* ---------------------------------------------------------------------------
   rpt.vw_monthly_kpis  (dashboard-ready monthly grain)
--------------------------------------------------------------------------- */
CREATE OR ALTER VIEW rpt.vw_monthly_kpis
AS
SELECT
    encounter_month,
    encounter_class,
    payer_category,
    COUNT(*)                AS encounters,
    SUM(is_zero_coverage)   AS zero_coverage_encounters,
    SUM(is_over_24h)        AS encounters_over_24h,
    SUM(total_claim_cost)   AS total_claim_cost,
    SUM(payer_coverage)     AS payer_coverage,
    SUM(uncovered_cost)     AS uncovered_cost,
    SUM(procedure_count)    AS procedures,
    SUM(procedure_cost)     AS procedure_cost
FROM rpt.vw_encounters
GROUP BY encounter_month, encounter_class, payer_category;
GO

SELECT N'rpt.vw_encounters' AS view_name, COUNT(*) AS row_count FROM rpt.vw_encounters
UNION ALL SELECT N'rpt.vw_inpatient_stays',     COUNT(*) FROM rpt.vw_inpatient_stays
UNION ALL SELECT N'rpt.vw_patient_summary',     COUNT(*) FROM rpt.vw_patient_summary
UNION ALL SELECT N'rpt.vw_procedures_enriched', COUNT(*) FROM rpt.vw_procedures_enriched
UNION ALL SELECT N'rpt.vw_monthly_kpis',        COUNT(*) FROM rpt.vw_monthly_kpis;
GO
