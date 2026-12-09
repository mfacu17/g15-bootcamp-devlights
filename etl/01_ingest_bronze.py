import os
from pyspark.sql import SparkSession, functions as F

RAW_DIR = "./data/raw"
BRONZE_DIR = "./data/bronze"

TABLES = [
    "brands", "categories", "customers",
    "order_items", "orders", "products",
    "staffs", "stocks", "stores"
]


def add_whitespace_noise(df, cols, seed=42):
    """Inject leading, trailing, and duplicated internal spaces."""
    for i, c in enumerate(cols):
        r = F.rand(seed + i)
        noisy = F.concat(
            F.when(r < 0.30, F.lit("   ")).otherwise(F.lit("")),
            F.regexp_replace(F.col(c), " ", "  "),
            F.when(r > 0.70, F.lit("  ")).otherwise(F.lit(""))
        )
        df = df.withColumn(
            c,
            F.when(F.col(c).isNotNull() & (r < 0.45), noisy).otherwise(F.col(c))
        )
    return df


def add_casing_noise(df, cols, seed=100):
    """Randomly convert string values to uppercase or lowercase."""
    for i, c in enumerate(cols):
        r = F.rand(seed + i)
        df = df.withColumn(
            c,
            F.when(F.col(c).isNull(), F.col(c))
             .when(r < 0.25, F.upper(F.col(c)))
             .when(r < 0.50, F.lower(F.col(c)))
             .otherwise(F.col(c))
        )
    return df


def add_date_format_noise(df, date_cols, seed=200):
    """Mix ISO dates with dd/MM/yyyy and yyyy/MM/dd string formats."""
    for i, c in enumerate(date_cols):
        r = F.rand(seed + i)
        parsed = F.to_date(F.col(c), "yyyy-MM-dd")
        df = df.withColumn(
            c,
            F.when(parsed.isNull(), F.col(c))
             .when(r < 0.35, F.date_format(parsed, "dd/MM/yyyy"))
             .when(r < 0.55, F.date_format(parsed, "yyyy/MM/dd"))
             .otherwise(F.date_format(parsed, "yyyy-MM-dd"))
        )
    return df


def add_all_null_rows(spark, df, n_rows=10):
    """Append completely empty (all-null) records."""
    null_rows = [tuple(None for _ in df.columns) for _ in range(n_rows)]
    null_df = spark.createDataFrame(null_rows, schema=df.schema)
    return df.unionByName(null_df)


def add_exact_duplicates(df, fraction=0.04, seed=400):
    """Sample and append exact duplicate rows."""
    dups = df.sample(withReplacement=False, fraction=fraction, seed=seed)
    return df.unionByName(dups)


def main():
    spark = (
        SparkSession.builder
        .appName("BikeStore-Ingest-Bronze")
        .master("local[*]")
        .getOrCreate()
    )
    spark.sparkContext.setLogLevel("WARN")
    os.makedirs(BRONZE_DIR, exist_ok=True)

    for table in TABLES:
        df = (
            spark.read
            .option("header", True)
            .option("escape", '"')
            .csv(f"{RAW_DIR}/{table}.csv")
        )

        if table == "customers":
            df = add_whitespace_noise(df, ["first_name", "last_name", "city", "street"])
            df = add_casing_noise(df, ["state", "email", "first_name", "last_name", "city"])
        elif table == "orders":
            df = add_date_format_noise(df, ["order_date", "required_date", "shipped_date"])
        elif table == "products":
            df = add_whitespace_noise(df, ["product_name"])
        elif table == "brands":
            df = add_whitespace_noise(df, ["brand_name"])
        elif table == "categories":
            df = add_whitespace_noise(df, ["category_name"])
        elif table == "stores":
            df = add_whitespace_noise(df, ["store_name", "city"])
            df = add_casing_noise(df, ["state", "email", "city"])
        elif table == "staffs":
            df = add_whitespace_noise(df, ["first_name", "last_name"])
            df = add_casing_noise(df, ["email", "first_name", "last_name"])

        if table in ["orders", "order_items", "customers", "products", "stocks"]:
            df = add_exact_duplicates(df, fraction=0.04)
            df = add_all_null_rows(spark, df, n_rows=10)

        out_path = f"{BRONZE_DIR}/{table}"
        df.write.mode("overwrite").parquet(out_path)
        print(f"[BRONZE] {table:12s} -> {df.count()} records written to {out_path}")

    spark.stop()


if __name__ == "__main__":
    main()