/* =============================================================================
   Script 07 : Encounters & utilization
   -----------------------------------------------------------------------------
   Q1  KPIs at a glance
   Q2  Encounters and patients per year, with year-over-year change
   Q3  Encounter class mix by year
   Q4  Encounter duration: share over 24 hours and median length by class
   Q5  What brings patients in? Top 10 encounter reasons
   Q6  Seasonality: average encounters per calendar month
   Yearly trends use the 11 complete years 2011-2021. Money in USD.
   Run one query at a time: highlight it and press F5.
============================================================================= */

USE HospitalAnalytics;
GO

/* ---------------------------------------------------------------------------
   Q1. KPIs at a glance (all data, 2011-01-02 .. 2022-02-05)
--------------------------------------------------------------------------- */
SELECT
    COUNT(DISTINCT patient_id)                                             AS patients,
    COUNT(*)                                                               AS encounters,
    CAST(1.0 * COUNT(*) / COUNT(DISTINCT patient_id) AS DECIMAL(6,1))      AS encounters_per_patient,
    SUM(procedure_count)                                                   AS procedures,
    SUM(total_claim_cost)                                                  AS total_claim_cost,
    SUM(payer_coverage)                                                    AS payer_coverage,
    SUM(uncovered_cost)                                                    AS uncovered_cost,
    CAST(100.0 * SUM(payer_coverage) / SUM(total_claim_cost) AS DECIMAL(5,2)) AS coverage_rate_pct,
    CAST(AVG(total_claim_cost) AS DECIMAL(12,2))                           AS avg_claim_cost,
    CAST(100.0 * AVG(1.0 * is_zero_coverage) AS DECIMAL(5,2))              AS zero_coverage_encounters_pct,
    MIN(encounter_date)                                                    AS first_encounter,
    MAX(encounter_date)                                                    AS last_encounter
FROM rpt.vw_encounters;
GO

/* ---------------------------------------------------------------------------
   Q2. Encounters and unique patients per year (2011-2021)
   Techniques: GROUP BY year, LAG for year-over-year change
--------------------------------------------------------------------------- */
WITH y AS (
    SELECT encounter_year,
           COUNT(*)                   AS encounters,
           COUNT(DISTINCT patient_id) AS patients,
           SUM(total_claim_cost)      AS total_claim_cost,
           SUM(payer_coverage)        AS payer_coverage
    FROM rpt.vw_encounters
    WHERE encounter_year BETWEEN 2011 AND 2021
    GROUP BY encounter_year
)
SELECT encounter_year,
       encounters,
       CAST(100.0 * (encounters - LAG(encounters) OVER (ORDER BY encounter_year))
            / LAG(encounters) OVER (ORDER BY encounter_year) AS DECIMAL(7,2)) AS encounters_yoy_pct,
       patients,
       CAST(1.0 * encounters / patients AS DECIMAL(6,2))                        AS encounters_per_patient,
       CAST(total_claim_cost / encounters AS DECIMAL(12,2))                     AS avg_claim_cost,
       CAST(100.0 * payer_coverage / total_claim_cost AS DECIMAL(5,2))          AS coverage_rate_pct
FROM y
ORDER BY encounter_year;
GO

/* ---------------------------------------------------------------------------
   Q3. Encounter class mix by year (% of encounters)
   Techniques: pivot with conditional aggregation
--------------------------------------------------------------------------- */
SELECT
    encounter_year,
    COUNT(*)                                                                                          AS encounters,
    CAST(100.0 * SUM(CASE WHEN encounter_class = 'ambulatory' THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS ambulatory_pct,
    CAST(100.0 * SUM(CASE WHEN encounter_class = 'outpatient' THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS outpatient_pct,
    CAST(100.0 * SUM(CASE WHEN encounter_class = 'wellness'   THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS wellness_pct,
    CAST(100.0 * SUM(CASE WHEN encounter_class = 'urgentcare' THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS urgentcare_pct,
    CAST(100.0 * SUM(CASE WHEN encounter_class = 'emergency'  THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS emergency_pct,
    CAST(100.0 * SUM(CASE WHEN encounter_class = 'inpatient'  THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS inpatient_pct
FROM rpt.vw_encounters
WHERE encounter_year BETWEEN 2011 AND 2021
GROUP BY encounter_year
ORDER BY encounter_year;
GO

/* ---------------------------------------------------------------------------
   Q4. Encounter duration by class
   A few encounters last months or years (see data quality T05), so the
   median is used rather than the mean.
   Techniques: PERCENTILE_CONT per class, combined with grouped counts
--------------------------------------------------------------------------- */
WITH med AS (
    SELECT DISTINCT encounter_class,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY duration_hours)
               OVER (PARTITION BY encounter_class) AS median_hours
    FROM rpt.vw_encounters
)
SELECT
    e.encounter_class,
    COUNT(*)                                                         AS encounters,
    SUM(e.is_over_24h)                                               AS over_24h,
    COUNT(*) - SUM(e.is_over_24h)                                    AS up_to_24h,
    CAST(100.0 * SUM(e.is_over_24h) / COUNT(*) AS DECIMAL(5,2))      AS over_24h_pct,
    CAST(MAX(m.median_hours) AS DECIMAL(8,2))                        AS median_duration_hours
FROM rpt.vw_encounters e
JOIN med m ON m.encounter_class = e.encounter_class
GROUP BY e.encounter_class
UNION ALL
SELECT 'all classes', COUNT(*), SUM(is_over_24h), COUNT(*) - SUM(is_over_24h),
       CAST(100.0 * SUM(is_over_24h) / COUNT(*) AS DECIMAL(5,2)), NULL
FROM rpt.vw_encounters
ORDER BY encounters DESC;
GO

/* ---------------------------------------------------------------------------
   Q5. Top 10 encounter reasons (encounters with a recorded reason)
   Techniques: TOP with ties-safe ordering, share of total
--------------------------------------------------------------------------- */
SELECT TOP (10)
    reason_description,
    COUNT(*)                                                                    AS encounters,
    COUNT(DISTINCT patient_id)                                                  AS patients,
    SUM(total_claim_cost)                                                       AS total_claim_cost,
    CAST(AVG(total_claim_cost) AS DECIMAL(12,2))                                AS avg_claim_cost,
    CAST(100.0 * SUM(payer_coverage) / NULLIF(SUM(total_claim_cost), 0) AS DECIMAL(5,2)) AS coverage_rate_pct
FROM rpt.vw_encounters
WHERE reason_description IS NOT NULL
GROUP BY reason_description
ORDER BY encounters DESC, reason_description;
GO

/* ---------------------------------------------------------------------------
   Q6. Seasonality: average encounters per calendar month (2011-2021)
   Techniques: averaging over 11 years, DATENAME-free month labels
--------------------------------------------------------------------------- */
SELECT
    MONTH(encounter_date)                                                         AS month_number,
    CHOOSE(MONTH(encounter_date), 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
                                  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec')       AS [month],
    CAST(COUNT(*) / 11.0 AS DECIMAL(8,1))                                         AS avg_encounters,
    CAST(SUM(CASE WHEN encounter_class IN ('emergency', 'urgentcare') THEN 1 ELSE 0 END) / 11.0 AS DECIMAL(8,1)) AS avg_emergency_and_urgent,
    CAST(SUM(CASE WHEN encounter_class = 'inpatient' THEN 1 ELSE 0 END) / 11.0 AS DECIMAL(8,1))                   AS avg_inpatient
FROM rpt.vw_encounters
WHERE encounter_year BETWEEN 2011 AND 2021
GROUP BY MONTH(encounter_date)
ORDER BY month_number;
GO
