/* =============================================================================
   Script 08 : Cost & coverage
   -----------------------------------------------------------------------------
   Q7   How many encounters had zero payer coverage? By payer category and class
   Q8   Coverage by payer: volume, claim cost, coverage rate, uncovered cost
   Q9   Payer mix over time (share of encounters by payer category)
   Q10  Cost by encounter class: average, median and share of total cost
   Q11  Top 10 most frequent procedures and their average cost
   Q12  Top 10 most expensive procedures (performed at least 5 times)
   Run one query at a time: highlight it and press F5.
============================================================================= */

USE HospitalAnalytics;
GO

/* ---------------------------------------------------------------------------
   Q7. Zero payer coverage
   Techniques: GROUPING SETS for detail rows plus subtotals in one query
--------------------------------------------------------------------------- */
SELECT
    COALESCE(payer_category, 'ALL PAYERS')                                   AS payer_category,
    COALESCE(encounter_class, 'all classes')                                 AS encounter_class,
    COUNT(*)                                                                 AS encounters,
    SUM(is_zero_coverage)                                                    AS zero_coverage_encounters,
    CAST(100.0 * SUM(is_zero_coverage) / COUNT(*) AS DECIMAL(5,2))           AS zero_coverage_pct,
    SUM(CASE WHEN is_zero_coverage = 1 THEN total_claim_cost ELSE 0 END)     AS uncovered_claims_of_zero_coverage
FROM rpt.vw_encounters
GROUP BY GROUPING SETS ((payer_category), (payer_category, encounter_class), ())
ORDER BY GROUPING(payer_category), payer_category, GROUPING(encounter_class) DESC, encounters DESC;   -- subtotal first, then its classes
GO

/* ---------------------------------------------------------------------------
   Q8. Coverage by payer
   Techniques: share of total with SUM() OVER (), RANK()
--------------------------------------------------------------------------- */
SELECT
    RANK() OVER (ORDER BY COUNT(*) DESC)                                             AS volume_rank,
    payer_name,
    payer_category,
    COUNT(*)                                                                         AS encounters,
    CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER () AS DECIMAL(5,2))                   AS encounter_share_pct,
    COUNT(DISTINCT patient_id)                                                       AS patients,
    SUM(total_claim_cost)                                                            AS total_claim_cost,
    CAST(AVG(total_claim_cost) AS DECIMAL(12,2))                                     AS avg_claim_cost,
    SUM(payer_coverage)                                                              AS payer_coverage,
    CAST(100.0 * SUM(payer_coverage) / NULLIF(SUM(total_claim_cost), 0) AS DECIMAL(5,2)) AS coverage_rate_pct,
    SUM(uncovered_cost)                                                              AS uncovered_cost,
    CAST(100.0 * SUM(uncovered_cost) / SUM(SUM(uncovered_cost)) OVER () AS DECIMAL(5,2)) AS share_of_all_uncovered_pct
FROM rpt.vw_encounters
GROUP BY payer_name, payer_category
ORDER BY encounters DESC;
GO

/* ---------------------------------------------------------------------------
   Q9. Payer mix over time (2011-2021, % of encounters)
--------------------------------------------------------------------------- */
SELECT
    encounter_year,
    COUNT(*)                                                                                             AS encounters,
    CAST(100.0 * SUM(CASE WHEN payer_category = 'government' THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS government_pct,
    CAST(100.0 * SUM(CASE WHEN payer_category = 'private'    THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS private_pct,
    CAST(100.0 * SUM(CASE WHEN payer_category = 'uninsured'  THEN 1 ELSE 0 END) / COUNT(*) AS DECIMAL(5,2)) AS uninsured_pct,
    CAST(100.0 * SUM(CASE WHEN payer_category = 'uninsured' THEN total_claim_cost ELSE 0 END)
         / SUM(total_claim_cost) AS DECIMAL(5,2))                                                         AS uninsured_share_of_cost_pct
FROM rpt.vw_encounters
WHERE encounter_year BETWEEN 2011 AND 2021
GROUP BY encounter_year
ORDER BY encounter_year;
GO

/* ---------------------------------------------------------------------------
   Q10. Cost by encounter class
   Mean and median differ a lot: a few very expensive encounters pull the
   mean up, so both are shown.
--------------------------------------------------------------------------- */
WITH med AS (
    SELECT DISTINCT encounter_class,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY total_claim_cost)
               OVER (PARTITION BY encounter_class) AS median_claim_cost
    FROM rpt.vw_encounters
)
SELECT
    e.encounter_class,
    COUNT(*)                                                                          AS encounters,
    SUM(e.total_claim_cost)                                                           AS total_claim_cost,
    CAST(100.0 * SUM(e.total_claim_cost) / SUM(SUM(e.total_claim_cost)) OVER () AS DECIMAL(5,2)) AS share_of_cost_pct,
    CAST(AVG(e.total_claim_cost) AS DECIMAL(12,2))                                    AS avg_claim_cost,
    CAST(MAX(m.median_claim_cost) AS DECIMAL(12,2))                                   AS median_claim_cost,
    CAST(100.0 * SUM(e.payer_coverage) / NULLIF(SUM(e.total_claim_cost), 0) AS DECIMAL(5,2)) AS coverage_rate_pct
FROM rpt.vw_encounters e
JOIN med m ON m.encounter_class = e.encounter_class
GROUP BY e.encounter_class
ORDER BY total_claim_cost DESC;
GO

/* ---------------------------------------------------------------------------
   Q11. Top 10 most frequent procedures
--------------------------------------------------------------------------- */
SELECT TOP (10)
    code,
    description,
    COUNT(*)                                      AS times_performed,
    COUNT(DISTINCT patient_id)                    AS patients,
    CAST(AVG(base_cost) AS DECIMAL(12,2))         AS avg_base_cost,
    SUM(base_cost)                                AS total_base_cost
FROM rpt.vw_procedures_enriched
GROUP BY code, description
ORDER BY times_performed DESC, description;
GO

/* ---------------------------------------------------------------------------
   Q12. Top 10 most expensive procedures (average cost, performed >= 5 times)
   The minimum of 5 keeps one-off procedures from dominating the list.
--------------------------------------------------------------------------- */
SELECT TOP (10)
    code,
    description,
    COUNT(*)                                      AS times_performed,
    CAST(AVG(base_cost) AS DECIMAL(12,2))         AS avg_base_cost,
    MIN(base_cost)                                AS min_base_cost,
    MAX(base_cost)                                AS max_base_cost,
    SUM(base_cost)                                AS total_base_cost
FROM rpt.vw_procedures_enriched
GROUP BY code, description
HAVING COUNT(*) >= 5
ORDER BY avg_base_cost DESC, description;
GO
