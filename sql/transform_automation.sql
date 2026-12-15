-- STEP 5: Transformations + automation (streams & tasks)
-- CTAS = CREATE TABLE AS SELECT: build a table directly from a query.
-- Stream = change log on a table ("what rows are new since last read?").
-- Task = scheduled job (cron inside Snowflake). WHEN ... HAS_DATA means
--        "only run if the stream has new rows" -> saves warehouse credits.
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE ecom_wh;
USE DATABASE ecom_db;
USE SCHEMA ecom_db.raw;

-- 1. CLEAN: fix text, drop bad rows
CREATE OR REPLACE TABLE ecom_db.clean.orders AS
SELECT order_id,
       customer_id,
       UPPER(TRIM(product)) AS product,
       amount,
       order_date
FROM ecom_db.raw.orders
WHERE order_id IS NOT NULL
  AND amount > 0;

-- 2. MART: revenue per day
CREATE OR REPLACE TABLE ecom_db.mart.daily_revenue AS
SELECT order_date, SUM(amount) AS revenue
FROM ecom_db.clean.orders
GROUP BY order_date
ORDER BY order_date;

-- 3. Check
SELECT * FROM ecom_db.clean.orders ORDER BY order_id;
SELECT * FROM ecom_db.mart.daily_revenue;


-- 4. Stream: tracks new rows added to raw.orders
CREATE OR REPLACE STREAM ecom_db.raw.orders_stream ON TABLE ecom_db.raw.orders;

-- 5. Task: runs every minute, but only when the stream has new data
CREATE OR REPLACE TASK ecom_db.clean.refresh_pipeline
  WAREHOUSE = ecom_wh
  SCHEDULE = '1 MINUTE'
  WHEN SYSTEM$STREAM_HAS_DATA('ecom_db.raw.orders_stream')
AS
BEGIN
  INSERT INTO ecom_db.clean.orders
  SELECT order_id, customer_id, UPPER(TRIM(product)), amount, order_date
  FROM ecom_db.raw.orders_stream
  WHERE order_id IS NOT NULL AND amount > 0;

  CREATE OR REPLACE TABLE ecom_db.mart.daily_revenue AS
  SELECT order_date, SUM(amount) AS revenue
  FROM ecom_db.clean.orders
  GROUP BY order_date
  ORDER BY order_date;
END;

-- 6. Tasks start suspended, so switch it on
ALTER TASK ecom_db.clean.refresh_pipeline RESUME;


-- 7. New raw data arrives
INSERT INTO ecom_db.raw.orders VALUES
  (1011, 208, 'Tablet',    20000.00, '2026-12-06'),
  (1012, 209, '  webcam ',  3500.00, '2026-12-06'),
  (1013, 210, 'Mouse',      -100.00, '2026-12-06');

-- 8. The stream now holds 3 rows
SELECT * FROM ecom_db.raw.orders_stream;

-- 9. Run the task now instead of waiting a minute
EXECUTE TASK ecom_db.clean.refresh_pipeline;


SELECT COUNT(*) AS clean_rows FROM ecom_db.clean.orders;
SELECT * FROM ecom_db.mart.daily_revenue;
SELECT * FROM TABLE(ecom_db.information_schema.task_history()) ORDER BY scheduled_time DESC LIMIT 5;



-- Always suspend the task after a demo. If left RESUME'd it wakes the
-- warehouse every minute and burns credits even with no real work.
-- NOTE: after Step 6 (S3/Snowpipe), files land in RAW only. RESUME this
-- task (ALTER TASK ... RESUME) for them to flow RAW -> CLEAN -> MART.
ALTER TASK ecom_db.clean.refresh_pipeline SUSPEND;
SHOW TASKS IN SCHEMA ecom_db.clean;

