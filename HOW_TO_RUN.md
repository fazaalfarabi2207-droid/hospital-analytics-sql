# Panduan Menjalankan Proyek (SQL Server + SSMS)

Alurnya sama dengan proyek Olist dan Fuzzy Factory. Setiap langkah mencantumkan **hasil yang seharusnya muncul**. Total waktu sekitar 10 menit.

---

## Langkah 1 — Salin file CSV ke `C:\hospital_data\`

Buka PowerShell (klik kanan Start → *Terminal*), lalu jalankan:

```powershell
New-Item -ItemType Directory -Force C:\hospital_data
Copy-Item "C:\Users\ASUS\Downloads\Mini Project\SQL\Hospital+Patient+Records\*.csv" C:\hospital_data\
Get-ChildItem C:\hospital_data
```

Hasil yang benar: ada **6 file** di `C:\hospital_data`. Lima di antaranya file data, dan satu lagi `data_dictionary.csv`. File kamus data ini tidak dimuat, tapi tidak masalah ikut tersalin.

---

## Langkah 2 — Jalankan script secara berurutan

Untuk setiap file: tekan **Ctrl+O**, pilih file dari folder `hospital-analytics-sql\sql\`, tekan **F5**, lalu cek tab **Results** dan **Messages**.

### `00_create_database.sql`
Hasilnya satu baris: `database_name = HospitalAnalytics`, dan `project_schemas` berisi `hosp, rpt, stg`.

### `01_create_staging_tables.sql`
Hasilnya 5 tabel `stg`.

### `02_load_staging.sql`
Semua baris harus berstatus **`OK`**:

| file | expected_rows |
|---|---:|
| organizations.csv | 1 |
| payers.csv | 10 |
| patients.csv | 974 |
| encounters.csv | 27,891 |
| procedures.csv | 47,701 |

### `03_create_clean_tables.sql`
Hasilnya 5 tabel `hosp`. Jumlah foreign key: `encounters` 3, `procedures` 2, dan tabel lainnya 0.

### `04_transform_load.sql`
Di tab Messages harus muncul *Transform & load finished successfully.* Jumlah baris harus sama dengan tabel di Langkah 02.

### `05_data_quality_checks.sql`
- Tabel 1 (L01–L11): semua **PASS**.
- Tabel 2: **T03 berstatus `REVIEW` dengan nilai 3. Ini memang hasil yang benar.** Artinya ada 3 kunjungan yang tercatat setelah pasien meninggal. Ini temuan kualitas data yang sengaja dilaporkan, bukan error. Baris lain berstatus PASS atau INFO, misalnya M02 = 13,586.
- Tabel 3: 12 tahun, dari 2011 sampai 2022. Tahun 2022 ditandai *partial*.

### `06_create_views.sql`

| view_name | row_count |
|---|---:|
| rpt.vw_encounters | 27,891 |
| rpt.vw_inpatient_stays | 1,135 |
| rpt.vw_patient_summary | 974 |
| rpt.vw_procedures_enriched | 47,701 |
| rpt.vw_monthly_kpis | 2,234 |

---

## Langkah 3 — Analisis (`07` sampai `10`)

Blok satu query (mulai dari komentar `Q1.` sampai sebelum `GO`), lalu tekan F5.

**Titik cek:**

| Query | Yang dicek | Nilai yang benar |
|---|---|---|
| Q1 | patients / encounters | 974 / 27891 |
| Q1 | total_claim_cost / coverage_rate_pct | 101514375.52 / 30.63 |
| Q1 | zero_coverage_encounters_pct | 48.71 |
| Q8 | NO_INSURANCE: uncovered_cost / share_of_all_uncovered_pct | 49259290.16 / 69.95 |
| Q10 | urgentcare: avg_claim_cost / median_claim_cost | 6369.16 / 142.58 |
| Q15 | cost_decile 1: share_of_cost_pct | 70.49 |
| Q17 | all years: discharges / readmissions / rate | 1135 / 409 / 36.04 |
| Q20 | all years: deaths / avg_age_at_death | 154 / 79.4 |

---

## Langkah 4 — GitHub

Kalau kamu sudah membuat repo kosong bernama `hospital-analytics-sql`, saya bisa langsung mengunggahnya seperti proyek Fuzzy Factory.

Kalau mau mengunggah sendiri:
1. Unggah isi folder `hospital-analytics-sql` ke repo itu.
2. Buat file `.gitignore` lewat **Add file → Create new file** kalau tidak ikut terunggah.
3. Isi bagian **About**, dan tambahkan **Topics** seperti `sql`, `sql-server`, `t-sql`, `healthcare-analytics`, `data-analyst`, `readmissions`.

---

## Troubleshooting

**`Operating system error code 5 (Access is denied)`**
Beri izin **Read** pada folder `C:\hospital_data` untuk akun `NT Service\MSSQL$SQLEXPRESS07`, lewat *Properties → Security → Edit → Add*.

**`ROW MISMATCH` dengan selisih 1 baris pada satu file**
File-file ini tidak diakhiri baris baru. Kalau versi SQL Server-mu melewatkan baris terakhir, tambahkan baris baru di akhir file lewat PowerShell, lalu jalankan ulang script 02:
```powershell
Get-ChildItem C:\hospital_data\*.csv | ForEach-Object { Add-Content -Path $_.FullName -Value "" }
```

**`The conversion of a varchar data type to a datetime2 data type...` atau nilai NULL di kolom waktu**
Format waktunya berbeda dari file asli Maven (`2011-01-02T09:26:36Z`). Pastikan kamu memakai file CSV asli, bukan file yang sudah dibuka lalu disimpan ulang di Excel.

**`The INSERT statement conflicted with the CHECK constraint`**
Ada data yang melanggar aturan, misalnya coverage lebih besar dari claim. Pada file asli hal ini tidak terjadi. Cek apakah file CSV-nya sudah diubah.

**Tanda ❌ merah di editor**
Itu peringatan IntelliSense, bukan error. Tekan **Ctrl+Shift+R** untuk menghilangkannya.

**Mengulang dari awal:**
```sql
USE master;
ALTER DATABASE HospitalAnalytics SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
DROP DATABASE HospitalAnalytics;
```
