USE ROLE ACCOUNTADMIN;
USE WAREHOUSE ecom_wh;
USE DATABASE ecom_db;
USE SCHEMA ecom_db.raw;

-- STEP 3: Semi-structured JSON
-- 1. File format for JSON (the file is one big array, so strip the outer brackets)
--    STRIP_OUTER_ARRAY = each {...} object becomes one table row (4 events = 4 rows)
CREATE OR REPLACE FILE FORMAT json_ff
  TYPE = 'JSON'
  STRIP_OUTER_ARRAY = TRUE;

-- 2. Stage for JSON files
CREATE OR REPLACE STAGE events_stage FILE_FORMAT = json_ff;

-- 3. Table with a single VARIANT column (holds a whole JSON object)
CREATE OR REPLACE TABLE raw.events (v VARIANT);


LIST @events_stage;

-- 4. Load
COPY INTO raw.events FROM @events_stage;

-- 5. See the raw JSON (4 rows, one per event)
SELECT * FROM raw.events;

-- 6. Pull out fields with : and cast with ::
--    v:customer_id  = go inside the VARIANT and take the customer_id field
--    ::INT / ::STRING = cast (convert) it to a normal typed column
SELECT v:customer_id::INT    AS customer_id,
       v:event_type::STRING  AS event_type
FROM raw.events;

-- 7. Explode the items array into one row per item
--    FLATTEN turns an array inside a row into many rows (1 event with 2 items = 2 rows)
--    LATERAL = f (the flattened rows) can reference v (the parent row)
SELECT v:customer_id::INT    AS customer_id,
       v:event_type::STRING  AS event_type,
       f.value:sku::STRING   AS sku,
       f.value:qty::INT      AS qty
FROM raw.events,
     LATERAL FLATTEN(input => v:items) f;