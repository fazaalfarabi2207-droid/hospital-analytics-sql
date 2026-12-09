/* =============================================================================
   Script 04 : Clean, convert and load staging -> hosp (typed tables)
   -----------------------------------------------------------------------------
   Cleaning rules (documented in docs/data_quality_report.md)
   R1  Every value: remove CR/LF left by line endings, trim spaces,
       empty string -> NULL.
   R2  ISO-8601 UTC timestamps ("2011-01-02T09:26:36Z") parsed with style 127
       and kept in UTC; dates ("1977-03-19") parsed with style 23.
   R3  Money stored as DECIMAL(12,2) USD.
   R4  Coordinates rounded to 6 decimals (about 0.1 m).
   R5  payer_category derived from the payer name:
         Medicare, Medicaid, Dual Eligible -> government
         NO_INSURANCE                      -> uninsured
         every other payer                 -> private
   R6  Encounter class and gender stored in lower / upper case consistently.
   The load runs in one transaction: either every table loads or none.
   This script is safe to re-run.
============================================================================= */

USE HospitalAnalytics;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    /* 0. Empty the clean tables (children first).
          TRUNCATE also restarts procedure_id at 1 (no table references it). */
    TRUNCATE TABLE hosp.procedures;
    DELETE FROM hosp.encounters;
    DELETE FROM hosp.patients;
    DELETE FROM hosp.payers;
    DELETE FROM hosp.organizations;

    /* 1. Organizations (R1, R4) */
    INSERT INTO hosp.organizations (organization_id, name, address, city, state, zip, latitude, longitude)
    SELECT
        TRIM(REPLACE(REPLACE(id, CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(name, CHAR(13), N''), CHAR(10), N'')),
        NULLIF(TRIM(REPLACE(REPLACE(address, CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(city,    CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(state,   CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(zip,     CHAR(13), N''), CHAR(10), N'')), N''),
        CAST(ROUND(TRY_CONVERT(FLOAT, TRIM(REPLACE(REPLACE(lat, CHAR(13), N''), CHAR(10), N''))), 6) AS DECIMAL(9,6)),
        CAST(ROUND(TRY_CONVERT(FLOAT, TRIM(REPLACE(REPLACE(lon, CHAR(13), N''), CHAR(10), N''))), 6) AS DECIMAL(9,6))
    FROM stg.organizations;

    /* 2. Payers (R1, R5) */
    INSERT INTO hosp.payers (payer_id, payer_name, payer_category, address, city, state_headquartered, zip, phone)
    SELECT
        TRIM(REPLACE(REPLACE(id, CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(name, CHAR(13), N''), CHAR(10), N'')),
        CASE WHEN TRIM(name) IN (N'Medicare', N'Medicaid', N'Dual Eligible') THEN 'government'
             WHEN TRIM(name) = N'NO_INSURANCE'                              THEN 'uninsured'
             ELSE 'private' END,
        NULLIF(TRIM(REPLACE(REPLACE(address,             CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(city,                CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(state_headquartered, CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(zip,                 CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(phone,               CHAR(13), N''), CHAR(10), N'')), N'')
    FROM stg.payers;

    /* 3. Patients (R1, R2, R4, R6) */
    INSERT INTO hosp.patients (patient_id, birth_date, death_date, prefix, first_name, last_name, suffix, maiden_name,
                               marital_status, race, ethnicity, gender, birthplace, address, city, state, county, zip,
                               latitude, longitude)
    SELECT
        TRIM(REPLACE(REPLACE(id, CHAR(13), N''), CHAR(10), N'')),
        TRY_CONVERT(DATE, NULLIF(TRIM(REPLACE(REPLACE(birthdate, CHAR(13), N''), CHAR(10), N'')), N''), 23),
        TRY_CONVERT(DATE, NULLIF(TRIM(REPLACE(REPLACE(deathdate, CHAR(13), N''), CHAR(10), N'')), N''), 23),
        NULLIF(TRIM(REPLACE(REPLACE(prefix,     CHAR(13), N''), CHAR(10), N'')), N''),
        TRIM(REPLACE(REPLACE(first_name,        CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(last_name,         CHAR(13), N''), CHAR(10), N'')),
        NULLIF(TRIM(REPLACE(REPLACE(suffix,     CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(maiden,     CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(UPPER(TRIM(REPLACE(REPLACE(marital, CHAR(13), N''), CHAR(10), N''))), N''),
        NULLIF(LOWER(TRIM(REPLACE(REPLACE(race,      CHAR(13), N''), CHAR(10), N''))), N''),
        NULLIF(LOWER(TRIM(REPLACE(REPLACE(ethnicity, CHAR(13), N''), CHAR(10), N''))), N''),
        UPPER(TRIM(REPLACE(REPLACE(gender, CHAR(13), N''), CHAR(10), N''))),
        NULLIF(TRIM(REPLACE(REPLACE(birthplace, CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(address,    CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(city,       CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(state,      CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(county,     CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(zip,        CHAR(13), N''), CHAR(10), N'')), N''),
        CAST(ROUND(TRY_CONVERT(FLOAT, TRIM(REPLACE(REPLACE(lat, CHAR(13), N''), CHAR(10), N''))), 6) AS DECIMAL(9,6)),
        CAST(ROUND(TRY_CONVERT(FLOAT, TRIM(REPLACE(REPLACE(lon, CHAR(13), N''), CHAR(10), N''))), 6) AS DECIMAL(9,6))
    FROM stg.patients;

    /* 4. Encounters (R1, R2, R3, R6) */
    INSERT INTO hosp.encounters (encounter_id, start_ts, stop_ts, patient_id, organization_id, payer_id, encounter_class,
                                 code, description, base_encounter_cost, total_claim_cost, payer_coverage,
                                 reason_code, reason_description)
    SELECT
        TRIM(REPLACE(REPLACE(id, CHAR(13), N''), CHAR(10), N'')),
        TRY_CONVERT(DATETIME2(0), TRIM(REPLACE(REPLACE(start_ts, CHAR(13), N''), CHAR(10), N'')), 127),
        TRY_CONVERT(DATETIME2(0), TRIM(REPLACE(REPLACE(stop_ts,  CHAR(13), N''), CHAR(10), N'')), 127),
        TRIM(REPLACE(REPLACE(patient,      CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(organization, CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(payer,        CHAR(13), N''), CHAR(10), N'')),
        LOWER(TRIM(REPLACE(REPLACE(encounterclass, CHAR(13), N''), CHAR(10), N''))),
        TRIM(REPLACE(REPLACE(code,        CHAR(13), N''), CHAR(10), N'')),
        TRIM(REPLACE(REPLACE(description, CHAR(13), N''), CHAR(10), N'')),
        TRY_CONVERT(DECIMAL(12,2), TRIM(REPLACE(REPLACE(base_encounter_cost, CHAR(13), N''), CHAR(10), N''))),
        TRY_CONVERT(DECIMAL(12,2), TRIM(REPLACE(REPLACE(total_claim_cost,    CHAR(13), N''), CHAR(10), N''))),
        TRY_CONVERT(DECIMAL(12,2), TRIM(REPLACE(REPLACE(payer_coverage,      CHAR(13), N''), CHAR(10), N''))),
        NULLIF(TRIM(REPLACE(REPLACE(reasoncode,        CHAR(13), N''), CHAR(10), N'')), N''),
        NULLIF(TRIM(REPLACE(REPLACE(reasondescription, CHAR(13), N''), CHAR(10), N'')), N'')
    FROM stg.encounters;

    /* 5. Procedures (R1, R2, R3) - sorted so procedure_id follows time order */
    INSERT INTO hosp.procedures (start_ts, stop_ts, patient_id, encounter_id, code, description, base_cost,
                                 reason_code, reason_description)
    SELECT start_ts, stop_ts, patient_id, encounter_id, code, description, base_cost, reason_code, reason_description
    FROM (
        SELECT
            TRY_CONVERT(DATETIME2(0), TRIM(REPLACE(REPLACE(start_ts, CHAR(13), N''), CHAR(10), N'')), 127) AS start_ts,
            TRY_CONVERT(DATETIME2(0), TRIM(REPLACE(REPLACE(stop_ts,  CHAR(13), N''), CHAR(10), N'')), 127) AS stop_ts,
            TRIM(REPLACE(REPLACE(patient,     CHAR(13), N''), CHAR(10), N''))                               AS patient_id,
            TRIM(REPLACE(REPLACE(encounter,   CHAR(13), N''), CHAR(10), N''))                               AS encounter_id,
            TRIM(REPLACE(REPLACE(code,        CHAR(13), N''), CHAR(10), N''))                               AS code,
            TRIM(REPLACE(REPLACE(description, CHAR(13), N''), CHAR(10), N''))                               AS description,
            TRY_CONVERT(DECIMAL(12,2), TRIM(REPLACE(REPLACE(base_cost, CHAR(13), N''), CHAR(10), N'')))     AS base_cost,
            NULLIF(TRIM(REPLACE(REPLACE(reasoncode,        CHAR(13), N''), CHAR(10), N'')), N'')            AS reason_code,
            NULLIF(TRIM(REPLACE(REPLACE(reasondescription, CHAR(13), N''), CHAR(10), N'')), N'')            AS reason_description
        FROM stg.procedures
    ) p
    ORDER BY start_ts, encounter_id, code;

    COMMIT TRANSACTION;
    PRINT N'Transform & load finished successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    PRINT N'Load FAILED and was rolled back. Nothing was changed in the hosp tables.';
    THROW;
END CATCH;
GO

SELECT 1 AS sort_order, N'hosp.organizations' AS table_name, COUNT(*) AS row_count FROM hosp.organizations
UNION ALL SELECT 2, N'hosp.payers',     COUNT(*) FROM hosp.payers
UNION ALL SELECT 3, N'hosp.patients',   COUNT(*) FROM hosp.patients
UNION ALL SELECT 4, N'hosp.encounters', COUNT(*) FROM hosp.encounters
UNION ALL SELECT 5, N'hosp.procedures', COUNT(*) FROM hosp.procedures
ORDER BY sort_order;
GO
