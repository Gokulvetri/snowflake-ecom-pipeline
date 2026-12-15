-- STEP 6: AWS S3 + IAM -> Storage Integration -> External Stage -> Snowpipe
-- Before running: replace <YOUR_BUCKET_NAME> and <YOUR_AWS_ACCOUNT_ID>
-- everywhere below (remove the angle brackets too). Never commit real
-- account IDs / bucket names to a public repo.
--
-- AWS side (do this in the AWS Console first):
--   1. Create S3 bucket <YOUR_BUCKET_NAME> with an orders/ folder.
--   2. Create IAM role snowflake_s3_role with a policy granting
--      s3:ListBucket + s3:GetObject on that bucket's orders/ prefix only.
--   3. After step 1 below, run DESC INTEGRATION and copy
--      STORAGE_AWS_IAM_USER_ARN + STORAGE_AWS_EXTERNAL_ID into the
--      role's trust policy (Principal + ExternalId). Snowflake can then
--      assume the role — no access keys anywhere.
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE ecom_wh;
USE DATABASE ecom_db;
USE SCHEMA ecom_db.raw;

-- 1. Storage integration: Snowflake <-> AWS trust between the two systems.
--    STORAGE_ALLOWED_LOCATIONS is a hard boundary: only this S3 prefix.
CREATE OR REPLACE STORAGE INTEGRATION s3_int
  TYPE = EXTERNAL_STAGE
  STORAGE_PROVIDER = 'S3'
  ENABLED = TRUE
  STORAGE_AWS_ROLE_ARN = 'arn:aws:iam::<YOUR_AWS_ACCOUNT_ID>:role/snowflake_s3_role'
  STORAGE_ALLOWED_LOCATIONS = ('s3://<YOUR_BUCKET_NAME>/orders/');

-- 2. Shows STORAGE_AWS_IAM_USER_ARN + STORAGE_AWS_EXTERNAL_ID for the IAM trust policy above.
DESC INTEGRATION s3_int;

-- 3. External stage: a stage that points at S3 instead of Snowflake storage.
CREATE OR REPLACE STAGE s3_orders_stage
  URL = 's3://<YOUR_BUCKET_NAME>/orders/'
  STORAGE_INTEGRATION = s3_int
  FILE_FORMAT = csv_ff;

LIST @s3_orders_stage;

-- 4. Snowpipe: auto-ingest. New .csv in s3://.../orders/ loads itself.
--    AWS wiring: S3 event notification (prefix orders/, suffix .csv)
--    -> copy the pipe's notification_channel (SHOW PIPES) as the target.
CREATE OR REPLACE PIPE raw.orders_pipe
  AUTO_INGEST = TRUE
  AS
  COPY INTO raw.orders
  FROM @s3_orders_stage;

SHOW PIPES;

-- 5. Verify: rows that arrived via S3/Snowpipe.
--    NOTE: these are in RAW only. RESUME the Step 5 task to flow them to CLEAN/MART.
SELECT order_id, product, amount, order_date
FROM ecom_db.raw.orders
WHERE order_id >= 1011
ORDER BY order_id;
