-- STEP 1: Setup — warehouse (compute) vs database (storage)
-- USE ROLE = run your SQL with this role's permissions.
-- ACCOUNTADMIN is the top admin role; use it only for setup tasks.
USE ROLE ACCOUNTADMIN;

-- WAREHOUSE = compute engine that runs queries. It stores no data.
--   XSMALL        = smallest size, cheapest (1 credit/hour while running)
--   AUTO_SUSPEND  = 60 -> switch OFF after 60 seconds with no query.
--                   This saves credits. No more activity = no more cost.
--   AUTO_RESUME   = TRUE -> switch back ON automatically on next query.
--                   So you don't need to start it manually every time.
-- IF NOT EXISTS = safe to re-run this file; it won't error or recreate.
CREATE WAREHOUSE IF NOT EXISTS ecom_wh
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE;

-- DATABASE = where data is stored. SCHEMA = folder inside a database.
-- Layer pattern: raw (bronze, as-is) -> clean (silver, fixed) -> mart (gold, reports)

CREATE DATABASE IF NOT EXISTS ecom_db;
CREATE SCHEMA IF NOT EXISTS ecom_db.raw;
CREATE SCHEMA IF NOT EXISTS ecom_db.clean;
CREATE SCHEMA IF NOT EXISTS ecom_db.mart;

USE WAREHOUSE ecom_wh;
USE DATABASE ecom_db;
USE SCHEMA ecom_db.raw;

-- Verify
SHOW SCHEMAS IN DATABASE ecom_db;
SELECT CURRENT_DATABASE(), CURRENT_SCHEMA();