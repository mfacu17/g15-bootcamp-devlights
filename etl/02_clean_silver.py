import os
import glob
import shutil
from pyspark.sql import SparkSession, functions as F
from pyspark.sql.types import IntegerType, DoubleType

RAW_DIR = "./data/raw"
BRONZE_DIR = "./data/bronze"
SILVER_DIR = "./data/silver"

SCHEMAS = {
    "brands": {"brand_id": IntegerType()},
    "categories": {"category_id": IntegerType()},
    "customers": {"customer_id": IntegerType(), "zip_code": IntegerType()},
    "order_items": {
        "order_id": IntegerType(), "item_id": IntegerType(),
        "product_id": IntegerType(), "quantity": IntegerType(),
        "list_price": DoubleType(), "discount": DoubleType()
    },
    "orders": {
        "order_id": IntegerType(), "customer_id": IntegerType(),
        "order_status": IntegerType(), "store_id": IntegerType(),
        "staff_id": IntegerType()
    },
    "products": {
        "product_id": IntegerType(), "brand_id": IntegerType(),
        "category_id": IntegerType(), "model_year": IntegerType(),
        "list_price": DoubleType()
    },
    "staffs": {
        "staff_id": IntegerType(), "active": IntegerType(),
        "store_id": IntegerType(), "manager_id": IntegerType()
    },
    "stocks": {
        "store_id": IntegerType(), "product_id": IntegerType(),
        "quantity": IntegerType()
    },
    "stores": {"store_id": IntegerType(), "zip_code": IntegerType()},
}

DATE_COLS = {
    "orders": ["order_date", "required_date", "shipped_date"]
}


def clean_dataframe(table, df):
    # 1. Drop completely null rows while preserving valid partial nulls
    df = df.dropna(how="all")

    # 2. Trim leading/trailing spaces and collapse multiple internal spaces
    for c in df.columns:
        df = df.withColumn(c, F.regexp_replace(F.trim(F.col(c)), r"\s+", " "))

    # 3. Standardize text casing
    if "state" in df.columns:
        df = df.withColumn("state", F.upper(F.col("state")))
    if "email" in df.columns:
        df = df.withColumn("email", F.lower(F.col("email")))
    for col_title in ["first_name", "last_name", "city"]:
        if col_title in df.columns:
            df = df.withColumn(col_title, F.initcap(F.col(col_title)))

    # 4. Normalize mixed date formats into ISO yyyy-MM-dd
    for dc in DATE_COLS.get(table, []):
        parsed = F.coalesce(
            F.to_date(F.col(dc), "yyyy-MM-dd"),
            F.to_date(F.col(dc), "dd/MM/yyyy"),
            F.to_date(F.col(dc), "yyyy/MM/dd")
        )
        df = df.withColumn(dc, F.date_format(parsed, "yyyy-MM-dd"))

    # 5. Split product_name into product_full_name and analytical model_name
    if table == "products":
        df = (
            df.withColumn("product_full_name", F.col("product_name"))
            .withColumn(
                "model_name",
                F.trim(
                    F.regexp_replace(
                        F.col("product_full_name"),
                        r"\s*-\s*\d{4}(?:/\d{4})*$",
                        ""
                    )
                )
            )
            .select(
                "product_id",
                "product_full_name",
                "model_name",
                "brand_id",
                "category_id",
                "model_year",
                "list_price"
            )
        )

    # 6. Cast numeric columns to target schema types
    for col_name, dtype in SCHEMAS.get(table, {}).items():
        df = df.withColumn(col_name, F.col(col_name).cast(dtype))

    # 7. Deduplicate after all text, date, and type normalizations
    df = df.dropDuplicates()

    return df


def write_single_csv(df, target_csv_path):
    """Coalesce partitions and export a single clean CSV file."""
    tmp_dir = f"{target_csv_path}_tmp"
    (
        df.coalesce(1)
        .write.mode("overwrite")
        .option("header", True)
        .option("escape", '"')
        .option("nullValue", "")
        .csv(tmp_dir)
    )
    part_file = glob.glob(f"{tmp_dir}/part-*.csv")[0]
    shutil.move(part_file, target_csv_path)
    shutil.rmtree(tmp_dir)


def main():
    spark = (
        SparkSession.builder
        .appName("BikeStore-Clean-Silver")
        .master("local[*]")
        .getOrCreate()
    )
    spark.sparkContext.setLogLevel("WARN")
    os.makedirs(SILVER_DIR, exist_ok=True)

    for table in SCHEMAS.keys():
        bronze_df = spark.read.parquet(f"{BRONZE_DIR}/{table}")
        silver_df = clean_dataframe(table, bronze_df)

        out_csv = f"{SILVER_DIR}/{table}.csv"
        write_single_csv(silver_df, out_csv)

        raw_df = (
            spark.read
            .option("header", True)
            .option("escape", '"')
            .csv(f"{RAW_DIR}/{table}.csv")
        )
        raw_count = raw_df.count()
        silver_count = silver_df.count()
        assert raw_count == silver_count, (
            f"Row count mismatch in {table}: raw={raw_count}, silver={silver_count}"
        )
        print(
            f"[SILVER OK] {table:12s} | bronze={bronze_df.count():4d} "
            f"-> silver={silver_count:4d} (raw={raw_count:4d})"
        )

    oi_silver = (
        spark.read
        .option("header", True)
        .option("escape", '"')
        .option("inferSchema", True)
        .csv(f"{SILVER_DIR}/order_items.csv")
    )
    metrics = oi_silver.agg(
        F.sum("quantity").alias("total_qty"),
        F.round(
            F.sum(F.col("quantity") * F.col("list_price") * (1 - F.col("discount"))),
            2
        ).alias("net_revenue")
    ).collect()[0]

    assert metrics["total_qty"] == 7078, f"Quantity mismatch: {metrics['total_qty']}"
    assert metrics["net_revenue"] == 7689116.56, f"Revenue mismatch: {metrics['net_revenue']}"
    print(
        f"\n[KPI VALIDATION OK] Units={metrics['total_qty']} | "
        f"Net Revenue=${metrics['net_revenue']:,.2f}"
    )

    spark.stop()


if __name__ == "__main__":
    main()