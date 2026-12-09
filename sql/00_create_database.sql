/* =============================================================================
   Hospital Analytics - Utilization, Cost, Coverage & Readmissions
   Script 00 : Create database and schemas
   Target    : Microsoft SQL Server 2017 or newer
   Run in    : SQL Server Management Studio (SSMS)
   -----------------------------------------------------------------------------
   Schemas
     stg  : raw staging tables, every column is text, loaded 1:1 from the CSVs
     hosp : clean, typed tables with keys and constraints
     rpt  : reporting views used by the analysis and dashboards
   This script is safe to re-run.
============================================================================= */

USE master;
GO

/* 1. Version check: BULK INSERT ... FORMAT = 'CSV' and TRIM() need SQL Server 2017+. */
IF CAST(SERVERPROPERTY('ProductMajorVersion') AS INT) < 14
BEGIN
    RAISERROR(N'This project needs SQL Server 2017 or newer. Run SELECT @@VERSION to check your version.', 16, 1);
    SET NOEXEC ON;
END;
GO

/* 2. Create the database (only if it does not exist yet). */
IF DB_ID(N'HospitalAnalytics') IS NULL
BEGIN
    CREATE DATABASE HospitalAnalytics;
    PRINT N'Database HospitalAnalytics created.';
END
ELSE
    PRINT N'Database HospitalAnalytics already exists - reusing it.';
GO

ALTER DATABASE HospitalAnalytics SET RECOVERY SIMPLE;
GO

USE HospitalAnalytics;
GO

/* 3. Create schemas. */
IF SCHEMA_ID(N'stg')  IS NULL EXEC (N'CREATE SCHEMA stg AUTHORIZATION dbo;');
IF SCHEMA_ID(N'hosp') IS NULL EXEC (N'CREATE SCHEMA hosp AUTHORIZATION dbo;');
IF SCHEMA_ID(N'rpt')  IS NULL EXEC (N'CREATE SCHEMA rpt AUTHORIZATION dbo;');
GO

SELECT
    DB_NAME()                                              AS database_name,
    CAST(SERVERPROPERTY('ProductVersion') AS NVARCHAR(50)) AS sql_server_version,
    CAST(SERVERPROPERTY('Edition') AS NVARCHAR(100))       AS sql_server_edition,
    (SELECT STRING_AGG(name, N', ') FROM sys.schemas WHERE name IN (N'stg', N'hosp', N'rpt')) AS project_schemas;
GO

SET NOEXEC OFF;
GO
