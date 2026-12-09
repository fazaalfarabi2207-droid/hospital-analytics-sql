/* =============================================================================
   Script 10 : Readmissions, conditions & outcomes
   -----------------------------------------------------------------------------
   Q17  30-day inpatient readmission rate by year
   Q18  Patients with the most 30-day readmissions (anonymised)
   Q19  Conditions with the highest total claim cost
   Q20  Mortality: deaths per year and age at death
   Readmission definition: see rpt.vw_inpatient_stays (script 06).
   Run one query at a time: highlight it and press F5.
============================================================================= */

USE HospitalAnalytics;
GO

/* ---------------------------------------------------------------------------
   Q17. 30-day inpatient readmission rate by discharge year
   Rate = discharges followed by a new admission within 30 days / discharges.
   The last line compares this strict definition with a broad one
   (any encounter within 30 days of any previous encounter).
   Techniques: rate from flags, UNION ALL for a total row,
               LAG over all encounters for the broad definition
--------------------------------------------------------------------------- */
SELECT
    CAST(discharge_year AS VARCHAR(10))                                  AS discharge_year,
    COUNT(*)                                                             AS inpatient_discharges,
    COUNT(DISTINCT patient_id)                                           AS patients,
    SUM(followed_by_readmission_30d)                                     AS readmissions_30d,
    CAST(100.0 * SUM(followed_by_readmission_30d) / COUNT(*) AS DECIMAL(5,2)) AS readmission_rate_pct,
    CAST(AVG(length_of_stay_days) AS DECIMAL(8,2))                       AS avg_length_of_stay_days
FROM rpt.vw_inpatient_stays
WHERE discharge_year BETWEEN 2011 AND 2021
GROUP BY discharge_year
UNION ALL
SELECT 'all years', COUNT(*), COUNT(DISTINCT patient_id), SUM(followed_by_readmission_30d),
       CAST(100.0 * SUM(followed_by_readmission_30d) / COUNT(*) AS DECIMAL(5,2)),
       CAST(AVG(length_of_stay_days) AS DECIMAL(8,2))
FROM rpt.vw_inpatient_stays
ORDER BY discharge_year;

/* Strict vs broad definition, in patients */
WITH any_enc AS (
    SELECT patient_id, start_ts,
           LAG(stop_ts) OVER (PARTITION BY patient_id ORDER BY start_ts, encounter_id) AS prev_stop
    FROM hosp.encounters
)
SELECT
    (SELECT COUNT(DISTINCT patient_id) FROM rpt.vw_inpatient_stays WHERE is_readmission_30d = 1) AS patients_inpatient_readmitted_30d,
    (SELECT COUNT(DISTINCT patient_id) FROM rpt.vw_inpatient_stays)                              AS patients_with_inpatient_stay,
    COUNT(DISTINCT patient_id)                                                                   AS patients_any_return_within_30d,
    (SELECT COUNT(*) FROM hosp.patients)                                                         AS all_patients
FROM any_enc
WHERE prev_stop IS NOT NULL
  AND DATEDIFF(DAY, prev_stop, start_ts) BETWEEN 0 AND 30;
GO

/* ---------------------------------------------------------------------------
   Q18. Patients with the most 30-day readmissions (anonymised)
   Techniques: DENSE_RANK, share of all readmissions
--------------------------------------------------------------------------- */
SELECT TOP (10)
    DENSE_RANK() OVER (ORDER BY readmissions_30d DESC)                          AS readmission_rank,
    LEFT(patient_id, 8)                                                         AS patient_ref,
    gender,
    age,
    CASE is_deceased WHEN 1 THEN 'yes' ELSE 'no' END                            AS deceased,
    main_payer,
    inpatient_stays,
    readmissions_30d,
    CAST(100.0 * readmissions_30d / SUM(readmissions_30d) OVER () AS DECIMAL(5,2)) AS share_of_all_readmissions_pct,
    total_claim_cost
FROM rpt.vw_patient_summary
WHERE inpatient_stays > 0
ORDER BY readmissions_30d DESC, total_claim_cost DESC;
GO

/* ---------------------------------------------------------------------------
   Q19. Conditions (encounter reasons) with the highest total claim cost
--------------------------------------------------------------------------- */
SELECT TOP (10)
    reason_description                                                          AS condition,
    COUNT(*)                                                                    AS encounters,
    COUNT(DISTINCT patient_id)                                                  AS patients,
    SUM(total_claim_cost)                                                       AS total_claim_cost,
    CAST(SUM(total_claim_cost) / COUNT(DISTINCT patient_id) AS DECIMAL(14,2))   AS cost_per_patient,
    CAST(100.0 * SUM(payer_coverage) / NULLIF(SUM(total_claim_cost), 0) AS DECIMAL(5,2)) AS coverage_rate_pct,
    SUM(uncovered_cost)                                                         AS uncovered_cost
FROM rpt.vw_encounters
WHERE reason_description IS NOT NULL
GROUP BY reason_description
ORDER BY total_claim_cost DESC;
GO

/* ---------------------------------------------------------------------------
   Q20. Mortality: deaths per year and age at death
   Techniques: aggregation on the patient summary, PERCENTILE_CONT
--------------------------------------------------------------------------- */
WITH d AS (
    SELECT YEAR(death_date) AS death_year, age, gender
    FROM rpt.vw_patient_summary
    WHERE is_deceased = 1
)
SELECT DISTINCT
    CAST(death_year AS VARCHAR(10))                                              AS death_year,
    COUNT(*)        OVER (PARTITION BY death_year)                               AS deaths,
    SUM(CASE WHEN gender = 'F' THEN 1 ELSE 0 END) OVER (PARTITION BY death_year)  AS female,
    SUM(CASE WHEN gender = 'M' THEN 1 ELSE 0 END) OVER (PARTITION BY death_year)  AS male,
    CAST(AVG(1.0 * age) OVER (PARTITION BY death_year) AS DECIMAL(5,1))          AS avg_age_at_death,
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY age) OVER (PARTITION BY death_year) AS DECIMAL(5,1)) AS median_age_at_death
FROM d
UNION ALL
SELECT DISTINCT
    'all years',
    COUNT(*) OVER (),
    SUM(CASE WHEN gender = 'F' THEN 1 ELSE 0 END) OVER (),
    SUM(CASE WHEN gender = 'M' THEN 1 ELSE 0 END) OVER (),
    CAST(AVG(1.0 * age) OVER () AS DECIMAL(5,1)),
    CAST(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY age) OVER () AS DECIMAL(5,1))
FROM d
ORDER BY death_year;
GO
