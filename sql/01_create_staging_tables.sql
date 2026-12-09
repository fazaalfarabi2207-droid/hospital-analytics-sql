/* =============================================================================
   Script 01 : Create staging tables (schema stg)
   -----------------------------------------------------------------------------
   Every column is text so the import never fails on a value; conversion and
   cleaning happen in script 04. Column order MUST match each CSV file.
   This script is safe to re-run (tables are dropped and recreated).
============================================================================= */

USE HospitalAnalytics;
GO

DROP TABLE IF EXISTS stg.encounters;
DROP TABLE IF EXISTS stg.organizations;
DROP TABLE IF EXISTS stg.patients;
DROP TABLE IF EXISTS stg.payers;
DROP TABLE IF EXISTS stg.procedures;
GO

-- encounters.csv (27,891 rows)
CREATE TABLE stg.encounters (
    id                   NVARCHAR(50)  NULL,
    start_ts             NVARCHAR(50)  NULL,
    stop_ts              NVARCHAR(50)  NULL,
    patient              NVARCHAR(50)  NULL,
    organization         NVARCHAR(50)  NULL,
    payer                NVARCHAR(50)  NULL,
    encounterclass       NVARCHAR(50)  NULL,
    code                 NVARCHAR(50)  NULL,
    description          NVARCHAR(400) NULL,
    base_encounter_cost  NVARCHAR(50)  NULL,
    total_claim_cost     NVARCHAR(50)  NULL,
    payer_coverage       NVARCHAR(50)  NULL,
    reasoncode           NVARCHAR(50)  NULL,
    reasondescription    NVARCHAR(400) NULL
);

-- organizations.csv (1 row)
CREATE TABLE stg.organizations (
    id       NVARCHAR(50)  NULL,
    name     NVARCHAR(200) NULL,
    address  NVARCHAR(200) NULL,
    city     NVARCHAR(100) NULL,
    state    NVARCHAR(50)  NULL,
    zip      NVARCHAR(20)  NULL,
    lat      NVARCHAR(50)  NULL,
    lon      NVARCHAR(50)  NULL
);

-- patients.csv (974 rows)
CREATE TABLE stg.patients (
    id          NVARCHAR(50)  NULL,
    birthdate   NVARCHAR(50)  NULL,
    deathdate   NVARCHAR(50)  NULL,
    prefix      NVARCHAR(20)  NULL,
    first_name  NVARCHAR(100) NULL,
    last_name   NVARCHAR(100) NULL,
    suffix      NVARCHAR(20)  NULL,
    maiden      NVARCHAR(100) NULL,
    marital     NVARCHAR(10)  NULL,
    race        NVARCHAR(50)  NULL,
    ethnicity   NVARCHAR(50)  NULL,
    gender      NVARCHAR(10)  NULL,
    birthplace  NVARCHAR(200) NULL,
    address     NVARCHAR(200) NULL,
    city        NVARCHAR(100) NULL,
    state       NVARCHAR(100) NULL,
    county      NVARCHAR(100) NULL,
    zip         NVARCHAR(20)  NULL,
    lat         NVARCHAR(50)  NULL,
    lon         NVARCHAR(50)  NULL
);

-- payers.csv (10 rows)
CREATE TABLE stg.payers (
    id                   NVARCHAR(50)  NULL,
    name                 NVARCHAR(100) NULL,
    address              NVARCHAR(200) NULL,
    city                 NVARCHAR(100) NULL,
    state_headquartered  NVARCHAR(50)  NULL,
    zip                  NVARCHAR(20)  NULL,
    phone                NVARCHAR(50)  NULL
);

-- procedures.csv (47,701 rows; the file has no ID column)
CREATE TABLE stg.procedures (
    start_ts           NVARCHAR(50)  NULL,
    stop_ts            NVARCHAR(50)  NULL,
    patient            NVARCHAR(50)  NULL,
    encounter          NVARCHAR(50)  NULL,
    code               NVARCHAR(50)  NULL,
    description        NVARCHAR(400) NULL,
    base_cost          NVARCHAR(50)  NULL,
    reasoncode         NVARCHAR(50)  NULL,
    reasondescription  NVARCHAR(400) NULL
);
GO

SELECT s.name AS schema_name, t.name AS table_name,
       (SELECT COUNT(*) FROM sys.columns c WHERE c.object_id = t.object_id) AS column_count
FROM sys.tables t
JOIN sys.schemas s ON s.schema_id = t.schema_id
WHERE s.name = N'stg'
ORDER BY t.name;
GO
