-- STEP 4: Time Travel (undo a DELETE) + zero-copy clone
-- Time Travel: old table versions are kept (default 1 day), so you can
-- read/restore data as it was BEFORE a statement. Clone: instant copy
-- that shares storage until you change it, so it costs ~nothing at first.
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE ecom_wh;
USE DATABASE ecom_db;
USE SCHEMA ecom_db.raw;

-- 1. Before: should be 10
SELECT COUNT(*) AS rows_before FROM raw.orders;

-- 2. Oops, delete everything
DELETE FROM raw.orders;

-- 3. Remember the ID of the DELETE query
--    Must run immediately after DELETE: LAST_QUERY_ID() = most recent query.
--    If any other query runs first, this will capture the wrong ID.
SET del_qid = LAST_QUERY_ID();

-- 4. After delete: should be 0
SELECT COUNT(*) AS rows_after_delete FROM raw.orders;

-- 5. Look at the table as it was just BEFORE the delete: should be 10
SELECT COUNT(*) AS rows_in_past FROM raw.orders BEFORE (STATEMENT => $del_qid);

-- 6. Restore the data
INSERT INTO raw.orders
SELECT * FROM raw.orders BEFORE (STATEMENT => $del_qid);

-- 7. Verify: should be 10 again
SELECT COUNT(*) AS rows_restored FROM raw.orders;



-- 8. Clone the whole database (instant, no extra storage at first)
CREATE OR REPLACE DATABASE ecom_dev CLONE ecom_db;

-- 9. The clone has its own copy of the data
SELECT COUNT(*) FROM ecom_dev.raw.orders;

-- 10. Change the clone only
DELETE FROM ecom_dev.raw.orders WHERE order_id = 1001;

-- 11. Compare: original still 10, clone now 9
SELECT COUNT(*) AS original FROM ecom_db.raw.orders;
SELECT COUNT(*) AS clone    FROM ecom_dev.raw.orders;

-- 12. Clean up the clone
DROP DATABASE IF EXISTS ecom_dev;

SELECT COUNT(*) AS orders_rows FROM ecom_db.raw.orders;