# Data

The CSV files are **not** stored in this repository.

Download: [Maven Analytics – Hospital Patient Records](https://mavenanalytics.io/data-playground/hospital-patient-records)

The project loads these 5 files, with their original names:

| File | Rows |
|---|---:|
| encounters.csv | 27,891 |
| procedures.csv | 47,701 |
| patients.csv | 974 |
| payers.csv | 10 |
| organizations.csv | 1 |

The download also contains `create_hospital_db.sql` (a MySQL script), `data_dictionary.csv`, `hospital_analytics_questions.sql` and `citation.txt`. They are reference material only and are not used by this project.

Put the CSV files in a folder the SQL Server service can read (default `C:\hospital_data\`), and set `@DataPath` in `sql/02_load_staging.sql` if you use another folder.
