-- STEP 8: Security (RBAC least-privilege) + cost control (resource monitor)
-- RBAC: permissions go to ROLES; users get roles. USAGE = "enter the building",
-- SELECT = "read these tables". You need both.
-- Before running: replace <YOUR_USERNAME> with your Snowflake username.
SELECT CURRENT_USER();

USE ROLE ACCOUNTADMIN;

-- 1. analyst = read-only role that can see MART only, never RAW/CLEAN.
CREATE ROLE IF NOT EXISTS analyst;

GRANT USAGE ON WAREHOUSE ecom_wh TO ROLE analyst;
GRANT USAGE ON DATABASE ecom_db TO ROLE analyst;
GRANT USAGE ON SCHEMA ecom_db.mart TO ROLE analyst;
GRANT SELECT ON ALL TABLES IN SCHEMA ecom_db.mart TO ROLE analyst;
-- FUTURE TABLES: tables created later in MART are granted automatically.
GRANT SELECT ON FUTURE TABLES IN SCHEMA ecom_db.mart TO ROLE analyst;

GRANT ROLE analyst TO USER <YOUR_USERNAME>;

SHOW GRANTS TO ROLE analyst;

-- 2. Test it: switch to analyst and prove the boundary works.
USE ROLE analyst;
USE WAREHOUSE ecom_wh;

SELECT * FROM ecom_db.mart.revenue_by_product;   -- should work
SELECT * FROM ecom_db.raw.orders;                -- should FAIL (no privilege)

USE ROLE ACCOUNTADMIN;

-- 3. Resource monitor = monthly credit budget guard for the warehouse.
--    XSMALL burns ~1 credit/hour while RUNNING. 80% -> NOTIFY (email),
--    100% -> SUSPEND (warehouse stops, credits stop burning).
CREATE OR REPLACE RESOURCE MONITOR trial_guard
  WITH CREDIT_QUOTA = 20
  FREQUENCY = MONTHLY
  START_TIMESTAMP = IMMEDIATELY
  TRIGGERS ON 80 PERCENT DO NOTIFY
           ON 100 PERCENT DO SUSPEND;

ALTER WAREHOUSE ecom_wh SET RESOURCE_MONITOR = trial_guard;

SHOW WAREHOUSES LIKE 'ECOM_WH';
