from pyspark.sql import functions as F
from pyspark.sql import DataFrame
from common_utils.common.scd_transform import scd2_merge_delta
from common_utils.common.utils import sk_hash_expr
from pyspark.sql.window import Window

def transform_dim_product(df: DataFrame ) -> DataFrame:
    # ── column expression map ──────────────────────────────────────────────────────

    transform_dim_product_df = {
    "product_id": F.trim(F.col("product_id")),
    "sku": F.trim(F.col("sku")),
    "product_sk": sk_hash_expr(["product_id", "sku"]),
    "abv_pct": F.col("abv_pct").cast("decimal(11,2)"),
    "brand": F.trim(F.col("brand")),
    "brand_family": F.trim(F.col("brand_family")),
    "launch_date": F.to_date(F.col("launch_date"), "yyyy-MM-dd"),
    "create_ts": F.col("_source_modified_at").cast("timestamp")
}

    # ── select derived from dict keys — single source of truth ────────────────────
    dim_product_df = (
        df
        .withColumns(transform_dim_product_df)
        .select(*transform_dim_product_df.keys())  # ← only silver columns, no bronze noise
    )
    df_uniq=dim_product_df.dropDuplicates()
    return dim_product_df

def transform_dim_brand(df: DataFrame) -> DataFrame:

    # Pass 1 — derive base columns from source
    pass1 = {
        "brand_id":         F.trim(F.col("brand")),
        "brand_family":     F.trim(F.col("brand_family")),
        "category":         F.trim(F.col("category")),
        "country_of_origin":F.trim(F.col("country_of_origin")),
        "create_ts":        F.col("_source_modified_at").cast("timestamp"),
    }

    # Pass 2 — derive SK from columns computed in pass 1
    pass2 = {
        "brand_sk": sk_hash_expr(["brand_id", "brand_family"]),
    }

    select_cols = list(pass1.keys()) + list(pass2.keys())

    return (
        df
        .withColumns(pass1)
        .withColumns(pass2)         # brand_id and brand_family now exist
        .select(*select_cols)
        .dropDuplicates(["brand_id"])
    )





def transform_dim_customer(df:DataFrame) -> DataFrame :
    customer_transformations = {
        # SK (generated)
        "customer_sk": sk_hash_expr(["customer_id"]),

        # pass-through columns
        "customer_id": F.col("customer_id"),
        "customer_name": F.col("customer_name"),
        "customer_type": F.col("customer_type"),
        "city": F.col("city"),
        "state_province": F.col("state_province"),
        "country": F.col("country"),
        "region": F.col("region"),
        "postal_code": F.col("postal_code"),
        "account_manager": F.col("account_manager"),
        "payment_terms": F.col("payment_terms"),

        # CAST columns
        "credit_limit": F.col("credit_limit").cast("decimal(15,2)"),
        "create_ts": F.col("_source_modified_at").cast("timestamp"),

    }
    #window = Window.partitionBy("customer_id").orderBy(F.col("create_ts").desc())
    customers_df = (df
                    .withColumns(customer_transformations)
                    .select(*customer_transformations.keys())
                    )
    return customers_df

def transform_d_channel(df:DataFrame) ->DataFrame:
    channel_transformations = {
        # pass-through
        "channel_id": F.col("channel_id"),
        "channel_name": F.col("channel_name"),
        "channel_type": F.col("channel_type"),
        "channel_group": F.col("channel_group"),
        "sub_channel": F.col("sub_channel"),
        "region": F.col("region"),

        # casts
        "is_active": F.col("is_active").cast("boolean"),
        "effective_date": F.to_date(F.col("effective_date"), "yyyy-MM-dd"),

        # surrogate key (MD5 of composite key)
        "channel_sk": sk_hash_expr(["channel_id", "channel_name", "channel_type", "channel_group", "sub_channel"]),
        "create_ts": F.try_to_timestamp(F.col("_source_modified_at"))
    }
    #window=Window.partitionBy(F.col("channel_sk")).orderBy(F.col("create_ts").desc())
    d_channel_df=(df
                  .withColumns(channel_transformations)
                  .select(*channel_transformations.keys())
                  )
    return d_channel_df

def transform_d_geography(df:DataFrame) -> DataFrame:
    geography_transformations = {
        # pass-through
        "country": F.col("country"),
        "region": F.col("region"),
        "state_province": F.col("state_province"),

        # derived column
        "geo_id": F.concat_ws(
            "_",
            F.col("country"),
            F.col("region"),
            F.col("state_province")
        ),

        # surrogate key (SK)
        "geo_sk": sk_hash_expr(["geo_id"]),
        "create_ts": F.col("_source_modified_at").cast("timestamp")
    }
    d_geography_df=(df
                    .withColumns(geography_transformations)
                    .select(*geography_transformations.keys())
                    )
    return d_geography_df

def transform_dim_promotion(df:DataFrame) -> DataFrame :
    promotion_transformations_1 = {
        # pass-through
        "promo_code": F.col("distribution_channel"),

        # derived column (assumption – adjust if needed)
        "promo_id": F.col("distribution_channel"),

        # literals (hardcoded)
        "promo_type": F.lit("STANDARD"),  # <-- change as per business rule
        "promo_status": F.lit("ACTIVE"),  # <-- change as per business rule
    }
    promotion_transformations_2 = {

        # surrogate key (SK)
        "promo_sk": sk_hash_expr(["promo_id"]),
        "create_ts": F.col("_source_modified_at").cast("timestamp")
    }
    return (df
            .withColumns(promotion_transformations_1)
            .withColumns(promotion_transformations_2)
            .select(*promotion_transformations_1.keys(),*promotion_transformations_2.keys())
            )



