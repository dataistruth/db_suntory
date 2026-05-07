from pyspark.sql import functions as F
from pyspark.sql import DataFrame
from common_utils.common.scd_transform import scd2_merge_delta
from common_utils.common.utils import sk_hash_expr
from pyspark.sql.window import Window

def transform_d_promotion(df:DataFrame)->DataFrame:
    promotion_transformations = {
        # pass-through
        "promo_code": F.col("distribution_channel"),

        # derived column (assumption – adjust if needed)
        "promo_id": F.col("distribution_channel"),

        # literals (hardcoded)
        "promo_type": F.lit("STANDARD"),  # <-- change as per business rule
        "promo_status": F.lit("ACTIVE"),  # <-- change as per business rule

        # surrogate key (SK)
        "promo_sk": sk_hash_expr(["promo_id"]),
    }
    d_promotion_df=(df
                    .withColumns(transform_d_promotion)
                    .select(*transform_d_promotion.keys()))

    return d_promotion_df



