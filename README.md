# Snowflake E-commerce Orders Pipeline

An end-to-end data pipeline on Snowflake. Order files land in S3, Snowpipe loads them automatically, streams and tasks clean and aggregate the data, and Snowpark builds reporting tables. Access is controlled with roles and cost is capped with a resource monitor.

Built as a hands-on project to learn Snowflake data engineering, one numbered step at a time.

![Architecture](docs/architecture.png)

## Tech stack

- **Snowflake** (30-day trial, AWS Singapore region), worked in Snowsight Workspaces
- **AWS S3 and IAM** for file storage and secure access through a storage integration
- **SQL** for DDL, loading, transformation, streams, tasks and security
- **Python (Snowpark)** for DataFrame analysis that runs inside Snowflake

## Pipeline layers

| Layer | Schema | Purpose |
|---|---|---|
| RAW | `ecom_db.raw` | Data exactly as it arrives (orders CSV, events JSON) |
| CLEAN | `ecom_db.clean` | Trimmed, standardised and filtered orders |
| MART | `ecom_db.mart` | Reporting tables (daily revenue, revenue by product) |

## Steps and what each demonstrates

| Step | File | Concepts | Result |
|---|---|---|---|
| 1 | `sql/setup.sql` | Warehouse (compute) vs database (storage), schemas, auto-suspend | XSMALL warehouse, 3 layer schemas |
| 2 | `sql/load_orders.sql` | File format, internal stage, `COPY INTO` | 10 order rows loaded |
| 3 | `sql/semi_structured.sql` | `VARIANT`, `:` paths, `::` casts, `FLATTEN` | 4 JSON events flattened into 6 item rows |
| 4 | `sql/time_travel_clone.sql` | Time Travel restore, zero-copy clone | Deleted table recovered, clone changed independently |
| 5 | `sql/transform_automation.sql` | CTAS transforms, streams, tasks | CLEAN and MART built, task refreshes on new data |
| 6 | `sql/s3_snowpipe.sql` | Storage integration, external stage, Snowpipe auto-ingest | File dropped in S3 loads with no manual step |
| 7 | `python/snowpark_analysis.py` | Snowpark DataFrames, `save_as_table` | Revenue by product table in MART |
| 8 | `sql/security_cost.sql` | RBAC (least privilege), resource monitor | `analyst` role sees MART only, 20 credit cap |

## Repository structure

```
snowflake-ecom-pipeline/
├── README.md
├── data/
│   ├── events.json
│   ├── orders.csv
│   └── orders_batch2.csv
├── sql/
│   ├── setup.sql
│   ├── load_orders.sql
│   ├── semi_structured.sql
│   ├── time_travel_clone.sql
│   ├── transform_automation.sql
│   ├── s3_snowpipe.sql
│   ├── snowpark_check.sql
│   └── security_cost.sql
├── python/
│   └── snowpark_analysis.py
└── docs/
    └── architecture.png
```

Run the files in the order of the step table above (setup first, security_cost last).

## Data quality handling

`orders.csv` contains deliberately dirty rows to show why the CLEAN layer exists:

- Extra whitespace and mixed case in product names, fixed with `UPPER(TRIM(product))`
- A negative amount, removed by `amount > 0`
- A missing `order_id`, removed by `order_id IS NOT NULL`

Raw has 10 rows and CLEAN has 8 after the initial transform.

## Sample output

Revenue by product, produced by the Snowpark script:

| Product | Revenue | Orders |
|---|---|---|
| LAPTOP | 164000.00 | 3 |
| MONITOR | 25700.00 | 2 |
| TABLET | 20000.00 | 1 |
| WEBCAM | 3500.00 | 1 |
| HEADPHONES | 2999.00 | 1 |
| KEYBOARD | 1499.00 | 1 |
| MOUSE | 799.50 | 1 |

## How to reproduce

1. Sign up for a Snowflake trial at signup.snowflake.com (AWS, nearest region). No credit card is needed for the trial.
2. Open a Workspace and run the SQL files in order: `setup`, `load_orders`, `semi_structured`, `time_travel_clone`, `transform_automation`.
3. For Step 6, create an S3 bucket with an `orders/` folder, an IAM policy that grants read access to that folder, and an IAM role. Create the storage integration in Snowflake, then copy `STORAGE_AWS_IAM_USER_ARN` and `STORAGE_AWS_EXTERNAL_ID` from `DESC INTEGRATION` into the role's trust policy.
4. Run `s3_snowpipe.sql`, copy the pipe's `notification_channel` into an S3 event notification (prefix `orders/`, suffix `.csv`), then upload `data/orders_batch2.csv` to the `orders/` folder.
5. Run `python/snowpark_analysis.py` inside a Snowsight Workspace.
6. Run `sql/security_cost.sql`.

Replace every placeholder in the SQL files (bucket name, AWS account ID, role ARN) with your own values. Remove the angle brackets as well, not just the text inside them.

## Cost and security notes

- The warehouse is XSMALL with `AUTO_SUSPEND = 60`.
- A resource monitor (`trial_guard`) notifies at 80 percent of 20 credits and suspends the warehouse at 100 percent.
- The scheduled task should be suspended after demos with `ALTER TASK ... SUSPEND`, otherwise it keeps waking the warehouse.
- Access to S3 uses an IAM role and storage integration. No AWS access keys are used or stored.
- Account IDs, role ARNs and external IDs are not committed to this repository.

## Key concepts covered

Separation of storage and compute, micro-partitions and stages, semi-structured data, Time Travel, zero-copy cloning, change data capture with streams, task scheduling, event-driven ingestion with Snowpipe, Snowpark, role-based access control and cost governance.

## Orchestration with Apache Airflow

DAG: `airflow/ecom_pipeline.py` (triggered manually)

1. `upload_to_s3`: uploads the orders CSV to S3
2. `wait_for_snowpipe`: sensor that checks COPY_HISTORY until the file is loaded
3. `transform`: merges new stream rows into CLEAN by order_id and rebuilds MART
4. `quality_check`: fails the run on null IDs, duplicate IDs or invalid amounts in CLEAN

Setup: AWS credentials via `aws configure`, and a Snowflake key-pair connection named `ecom` in `~/.snowflake/connections.toml`. Suspend the `refresh_pipeline` task so only Airflow transforms the data.

## Data flow

`S3 -> Snowpipe -> RAW -> stream -> CLEAN -> MART -> quality check`

This is an ELT pipeline: data is loaded first and transformed inside Snowflake.

| Layer | Contents |
|---|---|
| RAW | Data as it arrived, duplicates included |
| CLEAN | Trimmed, upper-cased, valid rows merged by order_id |
| MART | Daily revenue for reporting |

Re-uploading the same order IDs does not create duplicates in CLEAN.

## Known limitations

- The quality check runs after CLEAN and MART are updated, so it reports bad data but does not block it.
- The DAG is triggered manually and uploads one local file.
