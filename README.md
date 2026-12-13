# Data Mart: Meal Service and Food Waste Management (Campus Alimentar UPCoimbra)

Practical project developed for **Sistemas de Informação II (ISEC, 2026/2027)**.

**Group:**
- Maria Guimarães da Cruz Pilar Capitão (2024129644)
- Nelson Oliveira Cantante (2024135494)
- Thuane Vitoria Vieira de Lyra (2024144204)

---

## 1. Overview

This project implements an end-to-end Business Intelligence pipeline that extracts meal service records from two independent sources — the central operational MySQL database (`campus_alimentar_db`) and the local CSV export for unit `U016` (`servicos_cantina_local.csv`) — harmonizes and validates the data in Python (`06_ETL.py`), and loads a star-schema data mart (`DM_CampusAlimentar`) in SQL Server.

- **Star Schema Tables:** `DimTempo`, `DimUnidade`, `DimPeriodo`, `DimOrigem`, and `FatoServico`.
- **Analytics & Visualization:** Built in **Power BI Desktop** (`trabalhopratico.pbix`) in **Import** mode, connected exclusively to `DM_CampusAlimentar`.

---

## 2. Repository Structure

```text
.
├── README.md
├── sql/
│   ├── 01_CREATE_TABLES.sql
│   ├── 02_INSERT_DADOS.sql
│   ├── 03_CREATE_DATAMART.sql
│   ├── 04_POPULATE_DIMTEMPO.sql
│   ├── 05_POPULATE_DIM_FIXAS.sql
│   └── 07_VALIDACAO.sql
├── etl/
│   ├── 06_ETL.py
│   └── servicos_cantina_local.csv
├── powerbi/
│   └── trabalhopratico.pbix
└── docs/
    ├── Relatorio_SI2_TP.pdf
    └── Apresentacao_SI2_TP.pdf
```

---

## 3. Deliverable Contents

| File | Description |
|---|---|
| `sql/01_CREATE_TABLES.sql`, `sql/02_INSERT_DADOS.sql` | Operational MySQL database schema and initial load |
| `etl/servicos_cantina_local.csv` | Local service records for unit `U016` |
| `sql/03_CREATE_DATAMART.sql` | Data mart DDL in SQL Server (`DM_CampusAlimentar`) |
| `sql/04_POPULATE_DIMTEMPO.sql` | Date dimension population (`2023-01-01` to `2026-12-31`) |
| `sql/05_POPULATE_DIM_FIXAS.sql` | Static dimension initialization (`DimPeriodo` and `DimOrigem`) |
| `etl/06_ETL.py` | Python ETL pipeline (extraction, harmonization, validation, quarantine, SCD Type 2, and fact loading) |
| `sql/07_VALIDACAO.sql` | Read-only SQL validation and reconciliation queries against Power BI |
| `powerbi/trabalhopratico.pbix` | Power BI Desktop semantic model and 5-page dashboard |
| `docs/Relatorio_SI2_TP.pdf` | Complete technical report, tests, storage estimation, analysis, limitations, and AI annex |
| `docs/Apresentacao_SI2_TP.pdf` | Project presentation slides |

---

## 4. Requirements

- **MySQL Community Server** (and, optionally, MySQL Workbench)
- **SQL Server** (Developer or Express) with **SQL Server Management Studio (SSMS)**
- **ODBC Driver 18 for SQL Server**
- **Power BI Desktop**
- **Python 3** with the required packages:

```bash
pip install mysql-connector-python pyodbc
```

---

## 5. Execution Order

1. **Operational MySQL Database:** Run `sql/01_CREATE_TABLES.sql` and then `sql/02_INSERT_DADOS.sql` to create and populate `campus_alimentar_db`.
2. **Data Mart Database in SQL Server:** Create and select `DM_CampusAlimentar` in **SSMS** before running the schema and dimension scripts (since `03_CREATE_DATAMART.sql` leaves `CREATE DATABASE` / `USE` commented out, running without selecting `DM_CampusAlimentar` would target `master`):

   ```sql
   CREATE DATABASE DM_CampusAlimentar;
   GO
   USE DM_CampusAlimentar;
   GO
   ```

   Then run in order:   
      - `sql/03_CREATE_DATAMART.sql` (drops existing data mart tables and recreates them)
      - `sql/04_POPULATE_DIMTEMPO.sql` (`DimTempo`, `2023-01-01` to `2026-12-31`)
      - `sql/05_POPULATE_DIM_FIXAS.sql` (`DimPeriodo` and `DimOrigem`)

3. **Configure Connections:** Review and update the connection parameters at the top of `etl/06_ETL.py` (see **Section 6**).
4. **Run the ETL:** Place `servicos_cantina_local.csv` in the path configured via `CSV_PATH` (by default, in the same folder as `06_ETL.py`) and run:

   ```bash
   python 06_ETL.py
   ```

5. **Validate Load (Optional):** Run `sql/07_VALIDACAO.sql` in **SSMS** to verify data integrity and reconcile figures.
6. **Refresh Power BI:** Open `powerbi/trabalhopratico.pbix` in **Power BI Desktop** and select **Home → Refresh**.

> **Note:** `DimUnidade` is populated directly by the ETL pipeline (no separate populate script), and staging tables (`stg_unidade`, `stg_servico`) are created, loaded, and dropped automatically during ETL execution.

---

## 6. Configuration

Connection and execution parameters are defined at the top of `etl/06_ETL.py`:

- **MySQL:** `MYSQL_HOST`, `MYSQL_PORT`, `MYSQL_USER`, `MYSQL_PWD`, `MYSQL_DB`
- **SQL Server:** `MSSQL_HOST`, `MSSQL_PORT`, `MSSQL_USER`, `MSSQL_PWD`, `MSSQL_DB`, `MSSQL_DRIVER`
- **CSV & Versioning:** `CSV_PATH` (path to the `U016` CSV file) and `DATA_ALTERACAO` (optional `YYYY-MM-DD` start date for new `DimUnidade` versions; defaults to the ETL execution date when empty)

Default values in the script are local development examples (such as password `1234`) and are not real credentials. You can edit the file or override values via environment variables:

| Terminal | Set Variable | Clear Variable |
|---|---|---|
| Command Prompt (`cmd`) | `set MYSQL_PWD=...` | `set MYSQL_PWD=` |
| PowerShell | `$env:MYSQL_PWD="..."` | `$env:MYSQL_PWD=""` |

---

## 7. What the ETL Does

1. **Extraction:** Reads units and services from MySQL (`campus_alimentar_db`) and reads the local CSV (`UTF-8`, `;` delimiter, `DD/MM/YYYY` dates, decimal comma).
2. **Completion Filter:** Keeps only completed services (`concluido` in MySQL; `F` in CSV).
3. **Harmonization:** Maps `ALMOCO`/`JANTAR` → `ALM`/`JAN`, normalizes statuses (`F`/`C`/`P`), strips whitespace, and converts grams to kilograms using exact `Decimal` division (`/ 1000`) without rounding.
4. **Validation:** Checks positive service IDs, known units matching their expected source (`origem_registo`), valid periods, valid dates within the `DimTempo` calendar and on/after unit opening, presence and valid formatting of all 9 measures, non-negative values, `served ≤ prepared`, and mass balance (`|prepared - (served + leftover + waste)| ≤ 0.010 kg`).
5. **Deduplication:** Keeps one copy of identical duplicates; sends all versions of contradictory duplicates (same ID, different values) or conflicting `(unit, date, period)` records to quarantine.
6. **Quarantine Logging:** Writes rejected records to `quarentena.csv` (`origem;id_servico;motivo`) without any arbitrary data correction or imputation.
7. **Staging & Load:** Bulk-loads valid records into staging tables, updates dimensions, resolves natural keys to surrogate keys via `JOIN`, inserts new facts, and drops staging tables at the end.

---

## 8. Idempotency

Each service is uniquely identified by `(origem, service id)`. Because `load_fact` inserts only records that do not already exist (`NOT EXISTS`) and `FatoServico` enforces `UNIQUE` constraints, running the ETL again without new data inserts `0` facts (`Factos inseridos: 0`). `DimUnidade` is also idempotent when source attributes have not changed.

---

## 9. `DimUnidade` and Controlled Change (SCD Type 2)

In `DimUnidade`, the active version has `DataFim = 9999-12-31`:

- **Initial load:** One row per unit with `DataInicio` = opening date and `IdUnidadeAtual` = its own `IdUnidade`.
- **Changes to `NomeCampus`, `TipoUnidade`, or `LugaresSentados`:** Creates a new version starting on `DATA_ALTERACAO` (or the ETL run date if unset, since MySQL does not store the change timestamp), closes the prior version with `DataFim = DATEADD(DAY, -1, new.DataInicio)`, and updates `IdUnidadeAtual` across all versions of that unit to point to the latest version.
- **Changes only to `NomeUnidade` or location (`Concelho`, `Distrito`, `Latitude`, `Longitude`):** Updates the current version in place without creating a new version.
- **No changes:** Leaves `DimUnidade` untouched.
- **Fact linkage:** Each row in `FatoServico` joins to the `DimUnidade` version valid on the service date (`DataServico BETWEEN DataInicio AND DataFim`).

### Controlled Change Demonstration

1. Update unit `U001` in MySQL:

   ```sql
   UPDATE campus_alimentar_db.unidade
   SET lugares_sentados = lugares_sentados + 10
   WHERE codigo = 'U001';
   ```

2. Set the change date in your terminal and run the ETL:

   **Command Prompt (`cmd`):**
   ```cmd
   set DATA_ALTERACAO=2026-01-01
   python 06_ETL.py
   ```

   **PowerShell:**
   ```powershell
   $env:DATA_ALTERACAO="2026-01-01"
   python 06_ETL.py
   ```

   *(If `DATA_ALTERACAO` is not set, the new version starts on the execution date. Since that is after the last completed service on `30/09/2026`, the new version has no linked services.)*

3. Inspect the versions in **SSMS**:

   ```sql
   SELECT IdUnidade, CodigoUnidade, LugaresSentados, DataInicio, DataFim, IdUnidadeAtual
   FROM DimUnidade
   WHERE CodigoUnidade = 'U001';
   ```

4. Already-loaded facts stay linked to their original version. To reassign services after the change date to the new version, run once with `load_fact(mssql, full_reload=True)` in `main()` and then set `full_reload=False` again. To check service counts per version (e.g., `1,368` and `332` for `U001` with `2026-01-01`):

   ```sql
   SELECT u.IdUnidade, u.LugaresSentados, COUNT(*) AS Servicos
   FROM FatoServico f
   JOIN DimUnidade u ON u.IdUnidade = f.IdUnidade
   WHERE u.CodigoUnidade = 'U001'
   GROUP BY u.IdUnidade, u.LugaresSentados;
   ```

5. In **Power BI Desktop**, click **Home → Refresh** and inspect the **Alteração Controlada** page.

### Resetting to Initial State

Because SCD Type 2 preserves historical versions, simply setting `lugares_sentados = 300` and running the ETL would create a third version. To reset cleanly:

1. Restore `U001` in MySQL:

   ```sql
   UPDATE campus_alimentar_db.unidade
   SET lugares_sentados = 300
   WHERE codigo = 'U001';
   ```

2. Re-run `sql/03_CREATE_DATAMART.sql`, `sql/04_POPULATE_DIMTEMPO.sql`, and `sql/05_POPULATE_DIM_FIXAS.sql` in **SSMS** with `DM_CampusAlimentar` selected.
3. Clear `DATA_ALTERACAO` (`set DATA_ALTERACAO=` in `cmd` or `$env:DATA_ALTERACAO=""` in PowerShell) and run `python 06_ETL.py`.
4. Confirm `27,441` rows in `FatoServico` and a single `U001` version (`300` seats) in **SSMS**.
5. Refresh and save the report in **Power BI Desktop**.

---

## 10. Service Update and Controlled Change

- **Incremental run (`full_reload=False`):** Inserts only newly arrived services (idempotent).
- **Updates to existing services (`full_reload=True`):** Temporarily set `load_fact(mssql, full_reload=True)` in `main()` to truncate and reload `FatoServico` while keeping dimensions intact, then revert to `full_reload=False`.
- **Power BI:** Refresh the model in **Power BI Desktop** (**Import** mode) after running the ETL.

### Demonstration (`id_servico = 1`, `MYSQL` source)

1. Check initial value: `SELECT id_servico, receita_eur FROM campus_alimentar_db.servico WHERE id_servico = 1;`
2. Update value: `UPDATE campus_alimentar_db.servico SET receita_eur = receita_eur + 100 WHERE id_servico = 1;`
3. Run the ETL with `full_reload=True` (then set back to `False`).
4. Verify in SQL Server:

   ```sql
   SELECT f.IdServicoOrigem, f.ReceitaEur
   FROM FatoServico f
   JOIN DimOrigem o ON o.IdOrigem = f.IdOrigem
   WHERE o.CodigoOrigem = 'MYSQL' AND f.IdServicoOrigem = 1;
   ```

5. Restore original value (`UPDATE campus_alimentar_db.servico SET receita_eur = receita_eur - 100 WHERE id_servico = 1;`), run with `full_reload=True`, and verify `ReceitaEur = 487.73` and `SELECT COUNT(*) FROM FatoServico` = `27,441`.

| Record | Original | Changed | In Data Mart After ETL | Restored |
|---|---|---|---|---|
| `servico` 1, `receita_eur` | `487,73` | `587,73` (`+100`) | `587,73` | `487,73` |

---

## 11. Full Load Results

- **MySQL:** `24,764` completed services (`994` excluded: `626` planned and `368` cancelled)
- **CSV (`U016`):** `2,712` completed services read (`100` excluded: `62` planned, `37` cancelled, and `1` with unknown status `X`, ID `2557`)
- **Quarantine:** `27` rows (`19` validation rejections + `8` contradictory duplicate rows)
- **Identical duplicates removed:** `8`
- **`FatoServico` total:** `27,441` valid completed services (`24,764` `MYSQL` + `2,677` `CSV_LOCAL`)

---

## 12. Power BI and SQL Queries

### SQL Validation Queries (`sql/07_VALIDACAO.sql`)

A suite of 7 read-only queries executed on `DM_CampusAlimentar` in **SSMS** to verify `FatoServico` integrity (`27,441` rows, `0` negative values, `0` `served > prepared` cases, `0` mass balance errors) and reconcile metrics with Power BI (global KPIs, monthly waste rate evolution, unit rankings, `Unit × Period` matrix, `MYSQL` vs. `CSV_LOCAL` comparison, and `DimUnidade` SCD Type 2 versions).

### Power BI Dashboard (`powerbi/trabalhopratico.pbix`)

- **Connection & Semantic Model:** Connected to SQL Server (`DM_CampusAlimentar`) in **Import** mode using a star schema (`FatoServico`, `DimTempo`, `DimUnidade`, `DimPeriodo`, `DimOrigem`) and a dedicated `_Medidas` table with 10 explicit DAX measures.
- **Changing SQL Server Instance:** If your local SQL Server instance name or port differs, update it under **Transform data → Data source settings → Change source**.
- **Refreshing Data:** After running `etl/06_ETL.py`, open `powerbi/trabalhopratico.pbix` in **Power BI Desktop** and click **Home → Refresh**.
- **Shared Slicers:** Analytical pages share 5 slicers (`Ano`, `Período`, `Origem`, `Unidade`, and `Campus`).
- **Pages:**
  1. **HOME:** Landing page with navigation buttons to the analytical views.
  2. **Visão Geral:** 9 KPI cards (5 mandatory + 4 additional) and monthly **Waste Rate (%)** line chart with a `5.5%` global reference line.
  3. **Unidades e Períodos:** Unit-level charts for **Direct Cost per Served Meal (`€/refeição`)** and **Waste Rate (%)**, plus a **Food Waste (`kg`)** matrix by unit and period (`Almoço` / `Jantar`).
  4. **Integração por Origem:** Separate-scale comparison between `MYSQL` and `CSV_LOCAL` plus a reconciliation summary table by source.
  5. **Alteração Controlada:** Audit page for `DimUnidade` SCD Type 2 history (such as the `U001` `300 → 310` seats demonstration and reset to initial state).
