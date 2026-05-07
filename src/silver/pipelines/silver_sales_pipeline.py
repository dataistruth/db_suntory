# Databricks notebook source
import dlt
import sys
from pyspark.sql import functions as F



# ── Read bundle-injected config ──────────────────────────────────────
catalog       = spark.conf.get("bundle.catalog")
env           = spark.conf.get("bundle.env")
schema_bronze = spark.conf.get("bundle.schema.bronze")
schema_silver = spark.conf.get("bundle.schema.silver")
schema_gold   = spark.conf.get("bundle.schema.gold")
sourcePath    = spark.conf.get("bundle.sourcePath")

if sourcePath not in sys.path:
    sys.path.insert(0, sourcePath)

from src.silver.transform.dim_transform import  ( transform_dim_product, transform_dim_brand,
                transform_dim_customer, transform_d_channel , transform_d_geography,
                                                  transform_dim_promotion)

# ── Step 1: Declare target table explicitly ────────────────────────────
dlt.create_streaming_table(
    name    = "d_product",
    comment = "SCD Type 2 product dimension",
    expect_all = {
        # Warn but keep rows — for soft validation
        "valid_abv_pct": "abv_pct IS NULL OR TRY_CAST(abv_pct AS DECIMAL(11,2)) IS NOT NULL",
        "valid_launch_date": "launch_date IS NULL OR TRY_CAST(launch_date AS DATE) IS NOT NULL",
    },
    expect_all_or_fail = {
        # Hard stop — pipeline fails if any row violates
        "product_id_not_null": "product_id IS NOT NULL",
        "sku_not_null":        "sku IS NOT NULL",
    }
)

@dlt.view(name="d_product_staged")
def d_product_staged():
    df=dlt.read_stream(f"{catalog}.{schema_bronze}.raw_products")
    return(
        df
        .transform(transform_dim_product)
    )

dlt.apply_changes(
    target="d_product",
    source="d_product_staged",
    keys= ["product_id"],
    sequence_by="create_ts",
    stored_as_scd_type = 2,
    except_column_list = []
)

#Create transform_dim_brand
# 1. Declare target table
dlt.create_streaming_table(
    name    = "d_brand",
    comment = "Spirit brand dimension",
    expect_all = {
        "brand_id_not_null": "brand_id IS NOT NULL"
    }
)

# 2. Define the staged view
@dlt.view(name="d_brand_staged")
def d_brand_staged():
    df = dlt.read_stream(f"{catalog}.{schema_bronze}.raw_products")
    return df.transform(transform_dim_brand)

# 3. Wire SCD2
dlt.apply_changes(
    target             = "d_brand",
    source             = "d_brand_staged",
    keys               = ["brand_id"],           # brand_id alone is sufficient if it's a hash of brand+brand_family
    sequence_by        = "create_ts",
    stored_as_scd_type = 2
)

dlt.create_streaming_table(
    name="d_customer",
    comment="The table that store customer data",
    expect_all= {
        "customer_id_null_check" : "customer_id IS NOT NULL"
    }
)

@dlt.view(name="d_customer_staged")
def d_customer_staged():
    df = dlt.read_stream(f"{catalog}.{schema_bronze}.raw_customers")
    return df.transform(transform_dim_customer)

dlt.apply_changes(
    target="d_customer",
    source="d_customer_staged",
    keys=["customer_id"],
    sequence_by="create_ts",
    stored_as_scd_type =2
)

dlt.create_streaming_table(
    name="d_channel",
    comment="Stores the channel flows of sales",
    expect_all ={
            "channel_id_null_check" : "channel_id IS NOT NULL"
    }
)

@dlt.view(name="d_channel_staged")
def d_channel_staged():
    df = dlt.read_stream(f"{catalog}.{schema_bronze}.raw_distribution_channels")
    return df.transform(transform_d_channel)

dlt.apply_changes(
    target="d_channel",
    source="d_channel_staged",
    keys=["channel_id"],
    sequence_by ="create_ts",
    stored_as_scd_type = 2
)

dlt.create_streaming_table(
    name="d_geography",
    comment="Stores Geography information",

)

@dlt.view(name="d_geography_staged")
def d_geography_staged():
    df = dlt.read_stream(f"{catalog}.{schema_bronze}.raw_customers")
    return df.transform(transform_d_geography)

dlt.apply_changes(
    target="d_geography",
    source="d_geography_staged",
    keys=["geo_id"],
    sequence_by="create_ts",
    stored_as_scd_type =2
)


dlt.create_streaming_table(
    name="d_promotion",
    comment =" Stores the various promotion dim data",
    expect_all = {
        "promo_id_null_check" : "promo_id IS NOT NULL"
    }
)

@dlt.view(name="d_promotion_staged")
def d_promotion_staged():
    df = dlt.read_stream(f"{catalog}.{schema_bronze}.raw_sales_orders")
    return df.transform(transform_dim_promotion)

dlt.apply_changes(
    target="d_promotion",
    source="d_promotion_staged",
    keys=["promo_code"],
    sequence_by="promo_code",
    stored_as_scd_type=2
)







