"""
generate_fact_data.py
=====================
Generates JSONL test data for Suntory bronze fact tables using Faker.
Loads ID pools from data/ref/dim_ids.json (written by generate_dim_data.py)
to guarantee referential integrity across product_id, customer_id, channel_id.

Tables:
  - raw_sales_orders        (includes promo_codes_raw pipe-delimited)
  - raw_market_performance

IMPORTANT: Run generate_dim_data.py first so data/ref/dim_ids.json exists.

Usage:
    # Single run (default)
    python generate_fact_data.py

    # 5 loops with default 30s gap
    python generate_fact_data.py --loops 5

    # 5 loops with custom 60s gap
    python generate_fact_data.py --loops 5 --gap 60

    # Custom record counts
    python generate_fact_data.py --loops 3 --gap 30 --orders 200 --market 100

Output per loop:
    data/raw/raw_sales_orders/raw_sales_orders_<loop>_<timestamp>.jsonl
    data/raw/raw_market_performance/raw_market_performance_<loop>_<timestamp>.jsonl
"""

import json
import os
import random
import time
import argparse
import sys
from datetime import datetime, timezone, timedelta
import subprocess
def is_databricks():
    return "DATABRICKS_RUNTIME_VERSION" in os.environ

def ensure_faker():
    try:
        from faker import Faker
    except ImportError:
        if is_databricks():
            print("Installing faker in Databricks environment...")
            subprocess.check_call([sys.executable, "-m", "pip", "install", "faker"])
        else:
            raise

ensure_faker()
from faker import Faker
from faker import Faker

# ---------------------------------------------------------------------------
# Environment detection
# ---------------------------------------------------------------------------
IS_DATABRICKS = "DATABRICKS_RUNTIME_VERSION" in os.environ

# ---------------------------------------------------------------------------
# Args — argparse for local CLI, dbutils.widgets for Databricks notebook
# ---------------------------------------------------------------------------
if IS_DATABRICKS:
    # Register widgets so they show as dropdowns/inputs in the notebook UI
    dbutils.widgets.text("loops",  "1",  "Number of loops")
    dbutils.widgets.text("gap",    "30", "Gap between loops (seconds)")
    dbutils.widgets.text("orders", "100","Sales orders per loop")
    dbutils.widgets.text("market", "60", "Market perf records per loop")

    class Args:
        loops  = int(dbutils.widgets.get("loops"))
        gap    = int(dbutils.widgets.get("gap"))
        orders = int(dbutils.widgets.get("orders"))
        market = int(dbutils.widgets.get("market"))

    args = Args()
else:
    # Local — standard argparse CLI
    parser = argparse.ArgumentParser(description="Generate Suntory bronze fact test data")
    parser.add_argument("--loops",   type=int, default=1,   help="Number of generation loops (default: 1)")
    parser.add_argument("--gap",     type=int, default=30,  help="Seconds between loops (default: 30)")
    parser.add_argument("--orders",  type=int, default=100, help="Sales orders per loop (default: 100)")
    parser.add_argument("--market",  type=int, default=60,  help="Market performance records per loop (default: 60)")
    args, _ = parser.parse_known_args()

# ---------------------------------------------------------------------------
# Config — paths differ between local and Databricks
# ---------------------------------------------------------------------------
if IS_DATABRICKS:
    catalog       = os.getenv("CATALOG", "prod_db")
    bronze_schema = os.getenv("BRONZE_SCHEMA", "bronze")
    OUTPUT_BASE   = f"/Volumes/{catalog}/{bronze_schema}/raw_landing"
    REF_DIR       = f"/Volumes/{catalog}/{bronze_schema}/raw_landing/ref"
    REF_PATH      = f"{REF_DIR}/dim_ids.json"
else:
    OUTPUT_BASE = "/Users/mukeshsingh/spark/db_suntory/data/raw"
    REF_PATH    = "/Users/mukeshsingh/spark/db_suntory/data/ref/dim_ids.json"

SOURCE_FILE = "generate_fact_data.py"
fake = Faker()

print(f"  IS_DATABRICKS : {IS_DATABRICKS}")
print(f"  OUTPUT_BASE   : {OUTPUT_BASE}")
print(f"  loops={args.loops}  gap={args.gap}s  orders={args.orders}  market={args.market}\n")

# ---------------------------------------------------------------------------
# Load dim ID pools — referential integrity guarantee
# ---------------------------------------------------------------------------
if not os.path.exists(REF_PATH):
    raise FileNotFoundError(
        f"'{REF_PATH}' not found. Run generate_dim_data.py first."
    )

with open(REF_PATH) as f:
    dim_ids = json.load(f)

PRODUCT_IDS  = dim_ids["product_ids"]
CUSTOMER_IDS = dim_ids["customer_ids"]
CHANNEL_IDS  = dim_ids["channel_ids"]

print(f"  Loaded dim ID pools — "
      f"products={len(PRODUCT_IDS)}  "
      f"customers={len(CUSTOMER_IDS)}  "
      f"channels={len(CHANNEL_IDS)}\n")

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
PROMO_POOL = [
    "SUMMER24", "LOYALTY10", "BUNDLE5",  "NEWYEAR25",
    "FLASH20",  "VIP15",     "TRADE30",  "DUTY_FREE",
    "WELCOME5", "AUTUMN23",  "PREMIUM10","CELLAR20",
]

SALES_ORGS     = ["SO-APAC", "SO-EMEA", "SO-AMER", "SO-JPN"]
ORDER_STATUSES = ["OPEN", "CONFIRMED", "SHIPPED", "DELIVERED", "CANCELLED"]

CHANNEL_DIST_MAP = {
    "CH-001": "modern trade",    "CH-002": "specialty retail",
    "CH-003": "on-premise",      "CH-004": "on-premise",
    "CH-005": "ecommerce",       "CH-006": "ecommerce",
    "CH-007": "duty free",       "CH-008": "wholesale",
    "CH-009": "on-premise",      "CH-010": "on-premise",
}

REGIONS_BY_CHANNEL = {
    "CH-001": ("APAC",           "Japan"),
    "CH-002": ("Americas",       "United States"),
    "CH-003": ("EMEA",           "United Kingdom"),
    "CH-004": ("Japan Domestic", "Japan"),
    "CH-005": ("Americas",       "United States"),
    "CH-006": ("APAC",           "Singapore"),
    "CH-007": ("EMEA",           "France"),
    "CH-008": ("Japan Domestic", "Japan"),
    "CH-009": ("EMEA",           "Germany"),
    "CH-010": ("Americas",       "Canada"),
}

CURRENCY_MAP = {
    "Japan": "JPY", "United States": "USD", "United Kingdom": "GBP",
    "France": "EUR", "Germany": "EUR", "Australia": "AUD",
    "Singapore": "SGD", "Canada": "CAD",
}


def make_promo_codes_raw() -> str:
    n = random.choices([0, 1, 2, 3], weights=[20, 40, 28, 12])[0]
    if n == 0:
        return ""
    return "|".join(random.sample(PROMO_POOL, k=n))


def audit(batch_id: str) -> dict:
    return {
        "_source_file": SOURCE_FILE,
        "_ingested_at": datetime.now(timezone.utc).isoformat(),
        "_batch_id":    batch_id,
    }


def write_jsonl(records: list, table_name: str, file_name: str) -> None:
    out_dir = os.path.join(OUTPUT_BASE, table_name)
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, file_name)
    with open(out_path, "w") as f:
        for rec in records:
            f.write(json.dumps(rec) + "\n")
    print(f"    ✓  {out_path}  ({len(records)} records)")


# ===========================================================================
# Generators  (accept loop_num + batch_id so each loop has unique order IDs)
# ===========================================================================
def gen_raw_sales_orders(n: int, loop_num: int, batch_id: str) -> list:
    records   = []
    base_date = datetime(2024, 1, 1)
    # offset order IDs per loop so files never collide
    id_offset = (loop_num - 1) * n

    for i in range(1, n + 1):
        order_date  = base_date + timedelta(days=random.randint(0, 364))
        product_id  = random.choice(PRODUCT_IDS)
        customer_id = random.choice(CUSTOMER_IDS)
        channel_id  = random.choice(CHANNEL_IDS)
        region, country = REGIONS_BY_CHANNEL.get(channel_id, ("APAC", "Japan"))

        records.append({
            "order_id":             f"ORD-{str(id_offset + i).zfill(6)}",
            "order_line_id":        f"ORD-{str(id_offset + i).zfill(6)}-{random.randint(1, 5)}",
            "customer_id":          customer_id,
            "product_id":           product_id,
            "channel_id":           channel_id,
            "order_date":           order_date.strftime("%Y-%m-%d"),
            "quantity":             str(random.randint(1, 500)),
            "unit_price":           str(round(random.uniform(15.0, 350.0), 2)),
            "currency":             CURRENCY_MAP.get(country, "USD"),
            "sales_org":            random.choice(SALES_ORGS),
            "distribution_channel": CHANNEL_DIST_MAP.get(channel_id, "wholesale"),
            "order_status":         random.choice(ORDER_STATUSES),
            "region":               region,
            "country":              country,
            "promo_codes_raw":      make_promo_codes_raw(),
            **audit(batch_id),
        })
    return records


def gen_raw_market_performance(n: int, loop_num: int, batch_id: str) -> list:
    brands = [
        "Yamazaki 12", "Yamazaki 18", "Hibiki Harmony", "Hibiki 21",
        "Toki", "Roku Gin", "Haku Vodka", "Midori Melon",
        "The Premium Malt's", "Kinmugi",
    ]
    markets     = ["United States", "Japan", "United Kingdom", "France",
                   "Australia", "Germany", "Singapore", "Canada"]
    channels    = ["on-trade", "off-trade", "ecommerce", "duty-free"]
    competitors = [
        "Diageo - Johnnie Walker", "Pernod Ricard - Chivas Regal",
        "Beam Suntory - Jim Beam", "Bacardi - Dewar's",
        "Brown-Forman - Jack Daniel's", "LVMH - Glenmorangie",
    ]

    records   = []
    base_date = datetime(2024, 1, 1)
    id_offset = (loop_num - 1) * n

    for i in range(1, n + 1):
        volume_cases  = random.randint(500, 80_000)
        net_revenue   = round(volume_cases * random.uniform(80.0, 350.0), 2)
        gross_profit  = round(net_revenue  * random.uniform(0.28, 0.62), 2)

        records.append({
            "record_id":            f"MP-{str(id_offset + i).zfill(6)}",
            "brand":                random.choice(brands),
            "market":               random.choice(markets),
            "channel":              random.choice(channels),
            "report_date":          (base_date + timedelta(days=random.randint(0, 364))).strftime("%Y-%m-%d"),
            "volume_cases":         str(volume_cases),
            "volume_liters":        str(round(volume_cases * random.uniform(0.7, 1.5), 2)),
            "net_revenue":          str(net_revenue),
            "gross_profit":         str(gross_profit),
            "market_share_pct":     str(round(random.uniform(1.5, 38.0), 2)),
            "distribution_pct":     str(round(random.uniform(25.0, 97.0), 2)),
            "price_per_case":       str(round(net_revenue / volume_cases, 2)),
            "competitor_brand":     random.choice(competitors),
            "competitor_share_pct": str(round(random.uniform(2.0, 42.0), 2)),
            **audit(batch_id),
        })
    return records


# ===========================================================================
# Main loop
# ===========================================================================
if __name__ == "__main__":

    total_orders = 0
    total_market = 0

    print(f"{'='*60}")
    print(f"  Loops : {args.loops}")
    print(f"  Gap   : {args.gap}s between loops")
    print(f"  Orders: {args.orders} per loop")
    print(f"  Market: {args.market} per loop")
    print(f"{'='*60}\n")

    for loop in range(1, args.loops + 1):

        # Use a different random seed per loop so data varies
        random.seed(loop * 7)
        Faker.seed(loop * 7)

        ts       = datetime.now().strftime("%Y%m%d_%H%M%S")
        batch_id = f"batch_loop{loop:02d}_{ts}"

        print(f"  Loop {loop}/{args.loops}  [{ts}]  batch={batch_id}")

        sales_orders = gen_raw_sales_orders(args.orders, loop, batch_id)
        market_perf  = gen_raw_market_performance(args.market, loop, batch_id)

        write_jsonl(sales_orders, "raw_sales_orders",       f"raw_sales_orders_{loop:02d}_{ts}.jsonl")
        write_jsonl(market_perf,  "raw_market_performance", f"raw_market_performance_{loop:02d}_{ts}.jsonl")

        total_orders += len(sales_orders)
        total_market += len(market_perf)

        # Referential integrity check per loop
        product_set  = set(PRODUCT_IDS)
        customer_set = set(CUSTOMER_IDS)
        channel_set  = set(CHANNEL_IDS)
        broken = [
            r for r in sales_orders
            if r["product_id"]  not in product_set
            or r["customer_id"] not in customer_set
            or r["channel_id"]  not in channel_set
        ]
        status = "PASS" if not broken else f"FAIL ({len(broken)} broken FKs)"
        print(f"    RI check : {status}")

        # Wait before next loop (skip wait after last loop)
        if loop < args.loops:
            print(f"    Sleeping {args.gap}s before next loop...  (Ctrl+C to stop)\n")
            try:
                time.sleep(args.gap)
            except KeyboardInterrupt:
                print("\n  Interrupted by user. Exiting cleanly.")
                break

    print(f"\n{'='*60}")
    print(f"  Done. Total written:")
    print(f"    raw_sales_orders       : {total_orders} records")
    print(f"    raw_market_performance : {total_market} records")
    print(f"{'='*60}\n")