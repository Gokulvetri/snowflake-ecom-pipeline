from datetime import datetime
from pathlib import Path
import boto3
import snowflake.connector
from airflow.sdk import dag, task

BUCKET = "gokul-snowflake-ecom-2026"
FILE = Path.home() / "airflow-ecom/data/orders.csv"

@dag(dag_id="ecom_pipeline", schedule=None, catchup=False)
def ecom_pipeline():

    @task
    def upload_to_s3():
        key = f"orders/orders_{datetime.now():%Y%m%d_%H%M%S}.csv"
        boto3.client("s3").upload_file(str(FILE), BUCKET, key)
        print(f"Uploaded s3://{BUCKET}/{key}")
        return key

    @task.sensor(poke_interval=20, timeout=600)
    def wait_for_snowpipe(key):
        sql = """
            SELECT status, row_count
            FROM TABLE(ecom_db.information_schema.copy_history(
                TABLE_NAME => 'ecom_db.raw.orders',
                START_TIME => DATEADD(hour, -1, CURRENT_TIMESTAMP())))
            WHERE ENDSWITH(file_name, %s)
        """
        with snowflake.connector.connect(connection_name="ecom") as conn:
            row = conn.cursor().execute(sql, (Path(key).name,)).fetchone()
        print(f"Copy history: {row}")
        if row is None:
            return False
        if row[0] != "Loaded":
            raise ValueError(f"Load problem: {row}")
        return True

    @task
    def transform():
        with snowflake.connector.connect(connection_name="ecom") as conn:
            cur = conn.cursor()
            cur.execute("""
                MERGE INTO ecom_db.clean.orders t
                USING (
                    SELECT order_id, customer_id, UPPER(TRIM(product)) AS product, amount, order_date
                    FROM ecom_db.raw.orders_stream
                    WHERE order_id IS NOT NULL AND amount > 0
                    QUALIFY ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY order_date DESC) = 1
                ) s
                ON t.order_id = s.order_id
                WHEN MATCHED THEN UPDATE SET
                    customer_id = s.customer_id, product = s.product,
                    amount = s.amount, order_date = s.order_date
                WHEN NOT MATCHED THEN INSERT (order_id, customer_id, product, amount, order_date)
                    VALUES (s.order_id, s.customer_id, s.product, s.amount, s.order_date)
            """)
            print(f"Rows merged into CLEAN: {cur.rowcount}")
            cur.execute("""
                INSERT OVERWRITE INTO ecom_db.mart.daily_revenue
                SELECT order_date, SUM(amount)
                FROM ecom_db.clean.orders
                GROUP BY order_date
            """)

    @task
    def quality_check():
        with snowflake.connector.connect(connection_name="ecom") as conn:
            nulls, dups, bad = conn.cursor().execute("""
                SELECT COUNT_IF(order_id IS NULL),
                       COUNT(order_id) - COUNT(DISTINCT order_id),
                       COUNT_IF(amount IS NULL OR amount <= 0)
                FROM ecom_db.clean.orders
            """).fetchone()
        print(f"Null IDs: {nulls}, duplicates: {dups}, bad amounts: {bad}")
        if nulls or dups or bad:
            raise ValueError("Quality check failed")

    wait_for_snowpipe(upload_to_s3()) >> transform() >> quality_check()

ecom_pipeline()
