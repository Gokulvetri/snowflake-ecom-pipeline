USE ROLE ACCOUNTADMIN;
USE WAREHOUSE ecom_wh;
USE DATABASE ecom_db;
USE SCHEMA ecom_db.raw;

-- 1. Describe how the CSV is formatted
CREATE OR REPLACE FILE FORMAT csv_ff
  TYPE = 'CSV'
  SKIP_HEADER = 1
  FIELD_OPTIONALLY_ENCLOSED_BY = '"';

-- 2. Create a stage (a landing folder for files)
--    INTERNAL stage = Snowflake's own storage folder for files.
CREATE OR REPLACE STAGE orders_stage FILE_FORMAT = csv_ff;

-- 3. Create the target table
CREATE OR REPLACE TABLE raw.orders (
  order_id    INT,
  customer_id INT,
  product     STRING,
  amount      NUMBER(10,2),
  order_date  DATE
);

-- 4. Upload the file into the stage, then check what landed there.
--    NOTE: PUT runs in SnowSQL (CLI), not in a Snowsight worksheet.
--    In Snowsight, upload data/orders.csv via the stage's "+" / Upload UI instead.
--      PUT file://data/orders.csv @ecom_db.raw.orders_stage AUTO_COMPRESS=FALSE;
LIST @ecom_db.raw.orders_stage;

-- 5. Load the staged file into the table (stage already carries csv_ff, so COPY inherits it)
COPY INTO raw.orders FROM @orders_stage;

-- 6. Verify
SELECT * FROM raw.orders;
SELECT COUNT(*) FROM raw.orders;