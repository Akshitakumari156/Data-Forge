# Databricks notebook source
# Copies new and changed rows from Neon PostgreSQL into walmart.bronze.
# Run airflow/scripts/save_neon_secret.py once on your computer before this.

from delta.tables import DeltaTable

spark.conf.set("spark.sql.session.timeZone", "UTC")

BRONZE = "walmart.bronze"
WATERMARKS = f"{BRONZE}.pipeline_watermarks"
TABLES = {
    "customers": "customer_id",
    "employees": "employee_id",
    "order_items": "order_item_id",
    "orders": "order_id",
    "products": "product_id",
    "stores": "store_id",
}


def read_neon(query):
    return (
        spark.read.format("jdbc")
        .option("url", dbutils.secrets.get("neon", "jdbc_url"))
        .option("user", dbutils.secrets.get("neon", "user"))
        .option("password", dbutils.secrets.get("neon", "password"))
        .option("driver", "org.postgresql.Driver")
        .option("dbtable", f"({query}) AS source")
        .load()
    )

# COMMAND ----------

# Connection test: if this cell fails, Databricks cannot reach Neon.
display(read_neon("SELECT count(*) AS orders_in_neon FROM orders"))

# COMMAND ----------

spark.sql("CREATE CATALOG IF NOT EXISTS walmart")
spark.sql(f"CREATE SCHEMA IF NOT EXISTS {BRONZE}")
spark.sql(f"CREATE TABLE IF NOT EXISTS {WATERMARKS} (table_name STRING, last_updated TIMESTAMP)")

# COMMAND ----------

def ingest(table, key):
    target = f"{BRONZE}.{table}"

    saved = spark.sql(f"""
        SELECT date_format(max(last_updated), 'yyyy-MM-dd HH:mm:ss.SSSSSS') AS ts
        FROM {WATERMARKS} WHERE table_name = '{table}'
    """).first()["ts"]
    watermark = saved or "1900-01-01 00:00:00"

    changes = read_neon(
        f"SELECT * FROM {table} WHERE updated_timestamp > TIMESTAMP '{watermark}'"
    )

    if not spark.catalog.tableExists(target):
        changes.limit(0).write.saveAsTable(target)

    (
        DeltaTable.forName(spark, target).alias("t")
        .merge(changes.alias("s"), f"t.{key} = s.{key}")
        .whenMatchedUpdateAll()
        .whenNotMatchedInsertAll()
        .execute()
    )

    # Saved only after the MERGE succeeds, so a failed run is retried in full.
    spark.sql(f"""
        MERGE INTO {WATERMARKS} w
        USING (SELECT '{table}' AS table_name, max(updated_timestamp) AS last_updated FROM {target}) s
        ON w.table_name = s.table_name
        WHEN MATCHED THEN UPDATE SET last_updated = s.last_updated
        WHEN NOT MATCHED THEN INSERT (table_name, last_updated) VALUES (s.table_name, s.last_updated)
    """)
    print(f"{table}: {spark.table(target).count()} rows in bronze")


for table, key in TABLES.items():
    ingest(table, key)

print("Incremental pipeline completed successfully!")
