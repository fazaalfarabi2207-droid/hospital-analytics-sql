/* =============================================================================
   Script 03 : Create the clean, typed tables (schema hosp)
   -----------------------------------------------------------------------------
   Design notes
   - Synthea IDs are 36-character UUID strings -> CHAR(36).
   - Timestamps are ISO-8601 UTC in the source ("2011-01-02T09:26:36Z") and
     are stored as DATETIME2(0) in UTC, unchanged.
   - Money -> DECIMAL(12,2) USD; SNOMED-CT codes -> VARCHAR(20) (codes are
     identifiers, not numbers to calculate with).
   - procedures.csv has no ID, so procedure_id is an IDENTITY surrogate key.
   - payers gets a payer_category column (government / private / uninsured)
     that is derived in script 04.
   - Rules every claim must satisfy are enforced as CHECK constraints
     (stop >= start, coverage between 0 and the claim cost).
   This script is safe to re-run (views are dropped first, then the tables).
============================================================================= */

USE HospitalAnalytics;
GO

DROP VIEW  IF EXISTS rpt.vw_monthly_kpis;
DROP VIEW  IF EXISTS rpt.vw_procedures_enriched;
DROP VIEW  IF EXISTS rpt.vw_patient_summary;
DROP VIEW  IF EXISTS rpt.vw_inpatient_stays;
DROP VIEW  IF EXISTS rpt.vw_encounters;
DROP TABLE IF EXISTS hosp.procedures;
DROP TABLE IF EXISTS hosp.encounters;
DROP TABLE IF EXISTS hosp.patients;
DROP TABLE IF EXISTS hosp.payers;
DROP TABLE IF EXISTS hosp.organizations;
GO

CREATE TABLE hosp.organizations (
    organization_id  CHAR(36)      NOT NULL,
    name             VARCHAR(100)  NOT NULL,
    address          VARCHAR(100)  NULL,
    city             VARCHAR(50)   NULL,
    state            CHAR(2)       NULL,
    zip              CHAR(5)       NULL,
    latitude         DECIMAL(9,6)  NULL,
    longitude        DECIMAL(9,6)  NULL,
    CONSTRAINT PK_organizations PRIMARY KEY (organization_id)
);

CREATE TABLE hosp.payers (
    payer_id             CHAR(36)     NOT NULL,
    payer_name           VARCHAR(50)  NOT NULL,
    payer_category       VARCHAR(12)  NOT NULL,   -- government, private, uninsured
    address              VARCHAR(100) NULL,
    city                 VARCHAR(50)  NULL,
    state_headquartered  CHAR(2)      NULL,
    zip                  VARCHAR(10)  NULL,
    phone                VARCHAR(20)  NULL,
    CONSTRAINT PK_payers PRIMARY KEY (payer_id),
    CONSTRAINT UQ_payers_name UNIQUE (payer_name),
    CONSTRAINT CK_payers_category CHECK (payer_category IN ('government', 'private', 'uninsured'))
);

CREATE TABLE hosp.patients (
    patient_id      CHAR(36)       NOT NULL,
    birth_date      DATE           NOT NULL,
    death_date      DATE           NULL,
    prefix          VARCHAR(10)    NULL,
    first_name      NVARCHAR(50)   NOT NULL,
    last_name       NVARCHAR(50)   NOT NULL,
    suffix          VARCHAR(10)    NULL,
    maiden_name     NVARCHAR(50)   NULL,
    marital_status  CHAR(1)        NULL,     -- M married, S single
    race            VARCHAR(20)    NULL,
    ethnicity       VARCHAR(20)    NULL,
    gender          CHAR(1)        NOT NULL, -- M, F
    birthplace      NVARCHAR(100)  NULL,
    address         NVARCHAR(100)  NULL,
    city            NVARCHAR(50)   NULL,
    state           VARCHAR(30)    NULL,
    county          VARCHAR(30)    NULL,
    zip             CHAR(5)        NULL,
    latitude        DECIMAL(9,6)   NULL,
    longitude       DECIMAL(9,6)   NULL,
    CONSTRAINT PK_patients PRIMARY KEY (patient_id),
    CONSTRAINT CK_patients_gender  CHECK (gender IN ('M', 'F')),
    CONSTRAINT CK_patients_marital CHECK (marital_status IN ('M', 'S')),
    CONSTRAINT CK_patients_dates   CHECK (death_date IS NULL OR death_date >= birth_date)
);

CREATE TABLE hosp.encounters (
    encounter_id         CHAR(36)       NOT NULL,
    start_ts             DATETIME2(0)   NOT NULL,   -- UTC
    stop_ts              DATETIME2(0)   NOT NULL,   -- UTC
    patient_id           CHAR(36)       NOT NULL,
    organization_id      CHAR(36)       NOT NULL,
    payer_id             CHAR(36)       NOT NULL,
    encounter_class      VARCHAR(12)    NOT NULL,
    code                 VARCHAR(20)    NOT NULL,
    description          VARCHAR(120)   NOT NULL,
    base_encounter_cost  DECIMAL(12,2)  NOT NULL,
    total_claim_cost     DECIMAL(12,2)  NOT NULL,
    payer_coverage       DECIMAL(12,2)  NOT NULL,
    reason_code          VARCHAR(20)    NULL,
    reason_description   VARCHAR(120)   NULL,
    CONSTRAINT PK_encounters PRIMARY KEY (encounter_id),
    CONSTRAINT FK_encounters_patients      FOREIGN KEY (patient_id)      REFERENCES hosp.patients (patient_id),
    CONSTRAINT FK_encounters_organizations FOREIGN KEY (organization_id) REFERENCES hosp.organizations (organization_id),
    CONSTRAINT FK_encounters_payers        FOREIGN KEY (payer_id)        REFERENCES hosp.payers (payer_id),
    CONSTRAINT CK_encounters_class    CHECK (encounter_class IN ('ambulatory', 'outpatient', 'wellness', 'urgentcare', 'emergency', 'inpatient')),
    CONSTRAINT CK_encounters_times    CHECK (stop_ts >= start_ts),
    CONSTRAINT CK_encounters_amounts  CHECK (base_encounter_cost >= 0 AND total_claim_cost >= 0
                                             AND payer_coverage >= 0 AND payer_coverage <= total_claim_cost)
);

CREATE TABLE hosp.procedures (
    procedure_id        INT IDENTITY(1,1) NOT NULL,
    start_ts            DATETIME2(0)   NOT NULL,   -- UTC
    stop_ts             DATETIME2(0)   NOT NULL,   -- UTC
    patient_id          CHAR(36)       NOT NULL,
    encounter_id        CHAR(36)       NOT NULL,
    code                VARCHAR(20)    NOT NULL,
    description         VARCHAR(150)   NOT NULL,
    base_cost           DECIMAL(12,2)  NOT NULL,
    reason_code         VARCHAR(20)    NULL,
    reason_description  VARCHAR(120)   NULL,
    CONSTRAINT PK_procedures PRIMARY KEY (procedure_id),
    CONSTRAINT FK_procedures_patients   FOREIGN KEY (patient_id)   REFERENCES hosp.patients (patient_id),
    CONSTRAINT FK_procedures_encounters FOREIGN KEY (encounter_id) REFERENCES hosp.encounters (encounter_id),
    CONSTRAINT CK_procedures_times CHECK (stop_ts >= start_ts),
    CONSTRAINT CK_procedures_cost  CHECK (base_cost >= 0)
);
GO

CREATE INDEX IX_encounters_patient_start ON hosp.encounters (patient_id, start_ts) INCLUDE (stop_ts, encounter_class);
CREATE INDEX IX_encounters_start         ON hosp.encounters (start_ts) INCLUDE (encounter_class, payer_id, total_claim_cost, payer_coverage);
CREATE INDEX IX_encounters_payer         ON hosp.encounters (payer_id) INCLUDE (total_claim_cost, payer_coverage);
CREATE INDEX IX_procedures_encounter     ON hosp.procedures (encounter_id) INCLUDE (base_cost, code);
CREATE INDEX IX_procedures_code          ON hosp.procedures (code, description) INCLUDE (base_cost);
GO

SELECT t.name AS table_name,
       (SELECT COUNT(*) FROM sys.columns c WHERE c.object_id = t.object_id)             AS columns,
       (SELECT COUNT(*) FROM sys.foreign_keys f WHERE f.parent_object_id = t.object_id) AS foreign_keys
FROM sys.tables t
WHERE t.schema_id = SCHEMA_ID(N'hosp')
ORDER BY t.name;
GO
