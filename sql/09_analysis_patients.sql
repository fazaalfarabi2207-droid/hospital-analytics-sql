/* =============================================================================
   Script 09 : Patients
   -----------------------------------------------------------------------------
   Q13  Unique patients seen each quarter
   Q14  Patient profile by age group and gender
   Q15  Cost concentration: how much of the cost comes from the top 10% of patients?
   Q16  The 10 highest-cost patients (anonymised)
   Patient names exist in the source but are never shown: patients are
   identified by the first 8 characters of their ID.
   Run one query at a time: highlight it and press F5.
============================================================================= */

USE HospitalAnalytics;
GO

/* ---------------------------------------------------------------------------
   Q13. Unique patients seen each quarter
   Techniques: COUNT(DISTINCT) per quarter, quarter-over-quarter change
--------------------------------------------------------------------------- */
WITH q AS (
    SELECT encounter_year,
           encounter_quarter,
           COUNT(DISTINCT patient_id) AS unique_patients,
           COUNT(*)                   AS encounters
    FROM rpt.vw_encounters
    GROUP BY encounter_year, encounter_quarter
)
SELECT CONCAT(encounter_year, '-Q', encounter_quarter)                    AS [quarter],
       unique_patients,
       unique_patients - LAG(unique_patients) OVER (ORDER BY encounter_year, encounter_quarter) AS change_vs_prev_quarter,
       encounters,
       CAST(1.0 * encounters / unique_patients AS DECIMAL(6,2))           AS encounters_per_patient
FROM q
ORDER BY encounter_year, encounter_quarter;
GO

/* ---------------------------------------------------------------------------
   Q14. Patient profile by age group and gender (age at each encounter)
   Techniques: two-level grouping, shares within the whole population
--------------------------------------------------------------------------- */
SELECT
    age_group,
    gender,
    COUNT(DISTINCT patient_id)                                                  AS patients,
    COUNT(*)                                                                    AS encounters,
    CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS DECIMAL(5,2))              AS share_of_encounters_pct,
    CAST(AVG(total_claim_cost) AS DECIMAL(12,2))                                AS avg_claim_cost,
    CAST(100.0 * SUM(total_claim_cost) / SUM(SUM(total_claim_cost)) OVER () AS DECIMAL(5,2)) AS share_of_cost_pct,
    CAST(100.0 * SUM(payer_coverage) / NULLIF(SUM(total_claim_cost), 0) AS DECIMAL(5,2))     AS coverage_rate_pct
FROM rpt.vw_encounters
GROUP BY age_group, gender
ORDER BY age_group, gender;
GO

/* ---------------------------------------------------------------------------
   Q15. Cost concentration by patient decile
   Techniques: NTILE(10) with a deterministic tie-breaker, running share
--------------------------------------------------------------------------- */
WITH ranked AS (
    SELECT patient_id,
           total_claim_cost,
           NTILE(10) OVER (ORDER BY total_claim_cost DESC, patient_id) AS cost_decile
    FROM rpt.vw_patient_summary
),
deciles AS (
    SELECT cost_decile,
           COUNT(*)              AS patients,
           SUM(total_claim_cost) AS total_claim_cost
    FROM ranked
    GROUP BY cost_decile
)
SELECT cost_decile,
       patients,
       total_claim_cost,
       CAST(total_claim_cost / patients AS DECIMAL(14,2))                                          AS cost_per_patient,
       CAST(100.0 * total_claim_cost / SUM(total_claim_cost) OVER () AS DECIMAL(5,2))              AS share_of_cost_pct,
       CAST(100.0 * SUM(total_claim_cost) OVER (ORDER BY cost_decile ROWS UNBOUNDED PRECEDING)
            / SUM(total_claim_cost) OVER () AS DECIMAL(5,2))                                       AS cumulative_share_pct
FROM deciles
ORDER BY cost_decile;
GO

/* ---------------------------------------------------------------------------
   Q16. The 10 highest-cost patients (anonymised)
--------------------------------------------------------------------------- */
SELECT TOP (10)
    LEFT(patient_id, 8)                                                         AS patient_ref,
    gender,
    age,
    CASE is_deceased WHEN 1 THEN 'yes' ELSE 'no' END                            AS deceased,
    main_payer,
    encounters,
    inpatient_stays,
    emergency_visits,
    total_claim_cost,
    CAST(100.0 * payer_coverage / NULLIF(total_claim_cost, 0) AS DECIMAL(5,2))  AS coverage_rate_pct,
    uncovered_cost
FROM rpt.vw_patient_summary
ORDER BY total_claim_cost DESC;
GO
