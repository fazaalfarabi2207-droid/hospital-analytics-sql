/* =============================================================================
   Script 05 : Data quality checks
   -----------------------------------------------------------------------------
   Result sets
     1. Load reconciliation : staging vs clean rows, values and money totals
     2. Integrity & logic   : PASS when the result equals the expected value,
                              REVIEW when it does not, INFO for descriptive counts
     3. Yearly coverage     : encounters per year, used to choose the analysis
                              period (complete years only)
   Read-only: this script does not change any data.
============================================================================= */

USE HospitalAnalytics;
GO

SET NOCOUNT ON;

/* ---------------------------------------------------------------------------
   1. LOAD RECONCILIATION
--------------------------------------------------------------------------- */
DROP TABLE IF EXISTS #recon;
CREATE TABLE #recon (check_id VARCHAR(5), check_name NVARCHAR(200), staging_value BIGINT, clean_value BIGINT);

INSERT INTO #recon
SELECT 'L01', N'Rows: organizations', (SELECT COUNT(*) FROM stg.organizations), (SELECT COUNT(*) FROM hosp.organizations)
UNION ALL SELECT 'L02', N'Rows: payers',     (SELECT COUNT(*) FROM stg.payers),     (SELECT COUNT(*) FROM hosp.payers)
UNION ALL SELECT 'L03', N'Rows: patients',   (SELECT COUNT(*) FROM stg.patients),   (SELECT COUNT(*) FROM hosp.patients)
UNION ALL SELECT 'L04', N'Rows: encounters', (SELECT COUNT(*) FROM stg.encounters), (SELECT COUNT(*) FROM hosp.encounters)
UNION ALL SELECT 'L05', N'Rows: procedures', (SELECT COUNT(*) FROM stg.procedures), (SELECT COUNT(*) FROM hosp.procedures)
UNION ALL SELECT 'L06', N'Non-empty values: patients.deathdate',
          (SELECT COUNT(*) FROM stg.patients WHERE NULLIF(TRIM(REPLACE(deathdate, CHAR(13), N'')), N'') IS NOT NULL),
          (SELECT COUNT(death_date) FROM hosp.patients)
UNION ALL SELECT 'L07', N'Non-empty values: patients.zip',
          (SELECT COUNT(*) FROM stg.patients WHERE NULLIF(TRIM(REPLACE(zip, CHAR(13), N'')), N'') IS NOT NULL),
          (SELECT COUNT(zip) FROM hosp.patients)
UNION ALL SELECT 'L08', N'Non-empty values: encounters.reasoncode',
          (SELECT COUNT(*) FROM stg.encounters WHERE NULLIF(TRIM(REPLACE(reasoncode, CHAR(13), N'')), N'') IS NOT NULL),
          (SELECT COUNT(reason_code) FROM hosp.encounters)
UNION ALL SELECT 'L09', N'Money: SUM(total_claim_cost) in cents',
          (SELECT SUM(CAST(ROUND(TRY_CONVERT(DECIMAL(12,2), TRIM(REPLACE(total_claim_cost, CHAR(13), N''))) * 100, 0) AS BIGINT)) FROM stg.encounters),
          (SELECT SUM(CAST(total_claim_cost * 100 AS BIGINT)) FROM hosp.encounters)
UNION ALL SELECT 'L10', N'Money: SUM(payer_coverage) in cents',
          (SELECT SUM(CAST(ROUND(TRY_CONVERT(DECIMAL(12,2), TRIM(REPLACE(payer_coverage, CHAR(13), N''))) * 100, 0) AS BIGINT)) FROM stg.encounters),
          (SELECT SUM(CAST(payer_coverage * 100 AS BIGINT)) FROM hosp.encounters)
UNION ALL SELECT 'L11', N'Money: SUM(procedures.base_cost) in cents',
          (SELECT SUM(CAST(ROUND(TRY_CONVERT(DECIMAL(12,2), TRIM(REPLACE(REPLACE(base_cost, CHAR(13), N''), CHAR(10), N''))) * 100, 0) AS BIGINT)) FROM stg.procedures),
          (SELECT SUM(CAST(base_cost * 100 AS BIGINT)) FROM hosp.procedures);

SELECT check_id, check_name, staging_value, clean_value,
       CASE WHEN staging_value = clean_value THEN 'PASS' ELSE 'FAIL' END AS status
FROM #recon
ORDER BY check_id;

/* ---------------------------------------------------------------------------
   2. INTEGRITY & LOGIC CHECKS
--------------------------------------------------------------------------- */
DROP TABLE IF EXISTS #dq;
CREATE TABLE #dq (check_id VARCHAR(5), area NVARCHAR(30), check_description NVARCHAR(200),
                  result BIGINT, expected BIGINT, handling NVARCHAR(250));

/* --- Keys --- */
INSERT INTO #dq
SELECT 'K01', N'Keys', N'Procedures whose patient differs from the encounter''s patient', COUNT(*), 0, N'-'
FROM hosp.procedures p
JOIN hosp.encounters e ON e.encounter_id = p.encounter_id
WHERE p.patient_id <> e.patient_id;

INSERT INTO #dq
SELECT 'K02', N'Keys', N'Procedure rows that are exact duplicates', COUNT(*) - (SELECT COUNT(*) FROM (SELECT DISTINCT * FROM stg.procedures) d), 0, N'-'
FROM stg.procedures;

INSERT INTO #dq
SELECT 'K03', N'Keys', N'Patients without any encounter', COUNT(*), 0, N'-'
FROM hosp.patients p
WHERE NOT EXISTS (SELECT 1 FROM hosp.encounters e WHERE e.patient_id = p.patient_id);

/* --- Timeline --- */
INSERT INTO #dq
SELECT 'T01', N'Timeline', N'Encounters that start before the patient was born', COUNT(*), 0, N'-'
FROM hosp.encounters e
JOIN hosp.patients p ON p.patient_id = e.patient_id
WHERE CAST(e.start_ts AS DATE) < p.birth_date;

INSERT INTO #dq
SELECT 'T02', N'Timeline', N'Death certification encounters dated after death', COUNT(*), NULL,
       N'Expected: the certificate is issued after death'
FROM hosp.encounters e
JOIN hosp.patients p ON p.patient_id = e.patient_id
WHERE CAST(e.start_ts AS DATE) > p.death_date
  AND e.description = 'Death Certification';

INSERT INTO #dq
SELECT 'T03', N'Timeline', N'Other encounters dated after the patient''s death', COUNT(*), 0,
       N'Kept and flagged (is_after_death = 1 in rpt.vw_encounters)'
FROM hosp.encounters e
JOIN hosp.patients p ON p.patient_id = e.patient_id
WHERE CAST(e.start_ts AS DATE) > p.death_date
  AND e.description <> 'Death Certification';

INSERT INTO #dq
SELECT 'T04', N'Timeline', N'Encounters longer than 24 hours', COUNT(*), NULL,
       N'Reported in Q4; mostly inpatient stays'
FROM hosp.encounters
WHERE DATEDIFF(MINUTE, start_ts, stop_ts) > 24 * 60;

INSERT INTO #dq
SELECT 'T05', N'Timeline', N'Encounters longer than 30 days (up to 1,872 days)', COUNT(*), NULL,
       N'Outliers; duration statistics use the median'
FROM hosp.encounters
WHERE DATEDIFF(MINUTE, start_ts, stop_ts) > 30 * 24 * 60;

INSERT INTO #dq
SELECT 'T06', N'Timeline', N'Procedures timestamped outside their encounter''s start-stop window', COUNT(*), NULL,
       N'Generator artefact; procedures are linked by encounter_id, never by time'
FROM hosp.procedures p
JOIN hosp.encounters e ON e.encounter_id = p.encounter_id
WHERE p.start_ts < e.start_ts OR p.stop_ts > e.stop_ts;

INSERT INTO #dq
SELECT 'T07', N'Timeline', N'Inpatient stays that start before the previous stay ended (overlap)', COUNT(*), NULL,
       N'Not counted as readmissions (rpt.vw_inpatient_stays)'
FROM (SELECT start_ts,
             LAG(stop_ts) OVER (PARTITION BY patient_id ORDER BY start_ts, encounter_id) AS prev_stop
      FROM hosp.encounters
      WHERE encounter_class = 'inpatient') x
WHERE start_ts < prev_stop;

/* --- Money --- */
INSERT INTO #dq
SELECT 'M01', N'Money', N'Encounters with a total claim cost of 0', COUNT(*), NULL,
       N'Mostly death certification and hospice admissions; kept'
FROM hosp.encounters WHERE total_claim_cost = 0;

INSERT INTO #dq
SELECT 'M02', N'Money', N'Encounters with zero payer coverage', COUNT(*), NULL,
       N'Analysed in Q7'
FROM hosp.encounters WHERE payer_coverage = 0;

INSERT INTO #dq
SELECT 'M03', N'Money', N'Claims that differ from base cost + linked procedure costs', COUNT(*), NULL,
       N'Claims also include line items not in the data (medications, immunizations); claim and procedure costs are analysed separately'
FROM hosp.encounters e
LEFT JOIN (SELECT encounter_id, SUM(base_cost) AS procedure_cost FROM hosp.procedures GROUP BY encounter_id) p
       ON p.encounter_id = e.encounter_id
WHERE ABS(e.total_claim_cost - (e.base_encounter_cost + COALESCE(p.procedure_cost, 0))) > 0.01;

INSERT INTO #dq
SELECT 'M04', N'Money', N'Encounters with coverage above the claim cost', COUNT(*), 0,
       N'Also enforced by a CHECK constraint'
FROM hosp.encounters WHERE payer_coverage > total_claim_cost;

/* --- Patients --- */
INSERT INTO #dq
SELECT 'P01', N'Patients', N'Patients without a zip code', COUNT(*), NULL, N'Kept; zip is not used in the analysis'
FROM hosp.patients WHERE zip IS NULL;

INSERT INTO #dq
SELECT 'P02', N'Patients', N'Patients without marital status', COUNT(*), NULL, N'Kept'
FROM hosp.patients WHERE marital_status IS NULL;

INSERT INTO #dq
SELECT 'P03', N'Patients', N'Patients with a recorded death date', COUNT(*), NULL, N'Analysed in Q20'
FROM hosp.patients WHERE death_date IS NOT NULL;

INSERT INTO #dq
SELECT 'P04', N'Patients', N'Patients who used more than one payer over time', COUNT(*), NULL,
       N'Payer is analysed per encounter, not per patient'
FROM (SELECT patient_id FROM hosp.encounters GROUP BY patient_id HAVING COUNT(DISTINCT payer_id) > 1) x;

SELECT check_id, area, check_description, result, expected,
       CASE WHEN expected IS NULL THEN 'INFO'
            WHEN result = expected THEN 'PASS'
            ELSE 'REVIEW' END AS status,
       handling
FROM #dq
ORDER BY CASE LEFT(check_id, 1) WHEN 'K' THEN 1 WHEN 'T' THEN 2 WHEN 'M' THEN 3 ELSE 4 END, check_id;

/* ---------------------------------------------------------------------------
   3. YEARLY COVERAGE
   Encounters run from 2011-01-02 to 2022-02-05. Year-level analyses use the
   11 complete years 2011-2021; 2022 has only five weeks.
--------------------------------------------------------------------------- */
SELECT YEAR(start_ts)                 AS [year],
       COUNT(*)                       AS encounters,
       COUNT(DISTINCT patient_id)     AS patients,
       MIN(CAST(start_ts AS DATE))    AS first_encounter,
       MAX(CAST(start_ts AS DATE))    AS last_encounter,
       CASE WHEN YEAR(start_ts) BETWEEN 2011 AND 2021 THEN 'complete year' ELSE 'partial year (excluded from yearly trends)' END AS scope
FROM hosp.encounters
GROUP BY YEAR(start_ts)
ORDER BY [year];

DROP TABLE IF EXISTS #recon;
DROP TABLE IF EXISTS #dq;
GO
