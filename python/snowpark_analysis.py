# STEP 7: Snowpark (Python DataFrames that run INSIDE Snowflake)
# Snowpark translates this Python into SQL and runs it on the warehouse;
# your laptop only sends instructions, Snowflake does the computing.
# NOTE: get_active_session() only works inside a Snowsight Notebook/Worksheet.
from snowflake.snowpark.context import get_active_session
from snowflake.snowpark.functions import col, sum as sum_, count

# Session is already connected when run inside Snowsight
session = get_active_session()
session.use_warehouse("ECOM_WH")

orders = session.table("ECOM_DB.CLEAN.ORDERS")

# 1. Revenue and order count per product (= GROUP BY + SUM/COUNT in SQL)
#    sum_ has an underscore because `sum` is a built-in Python function name.
by_product = (
    orders.group_by("PRODUCT")
    .agg(sum_("AMOUNT").alias("TOTAL_REVENUE"), count("ORDER_ID").alias("ORDERS"))
    .sort(col("TOTAL_REVENUE").desc())
)
by_product.show()

# 2. Top 3 customers by spend
top_customers = (
    orders.group_by("CUSTOMER_ID")
    .agg(sum_("AMOUNT").alias("SPEND"))
    .sort(col("SPEND").desc())
    .limit(3)
)
top_customers.show()

# 3. Save the product summary as a MART table
by_product.write.mode("overwrite").save_as_table("ECOM_DB.MART.REVENUE_BY_PRODUCT")
print("Rows saved:", session.table("ECOM_DB.MART.REVENUE_BY_PRODUCT").count())