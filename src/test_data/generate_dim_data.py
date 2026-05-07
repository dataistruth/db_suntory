"""
generate_dim_data.py
====================
Generates JSONL test data for Suntory bronze dimension tables using Faker.
Saves generated ID pools to data/ref/ so generate_fact_data.py can load
them and guarantee referential integrity.

Tables:
  - raw_products
  - raw_customers
  - raw_distribution_channels

Usage:
    python generate_dim_data.py

Output:
    data/raw/raw_products/raw_products_001.jsonl
    data/raw/raw_customers/raw_customers_001.jsonl
    data/raw/raw_distribution_channels/raw_distribution_channels_001.jsonl
    data/ref/dim_ids.json   <- ID pools consumed by generate_fact_data.py
"""

import json
import os
import random
from datetime import datetime, timezone
import subprocess
import sys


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

# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------
if is_databricks():
    catalog       = os.getenv("CATALOG", "prod_db")
    bronze_schema = os.getenv("BRONZE_SCHEMA", "bronze")
    OUTPUT_BASE   = f"/Volumes/{catalog}/{bronze_schema}/raw_landing"
    REF_DIR       = f"/Volumes/{catalog}/{bronze_schema}/raw_landing/ref"
else:
    OUTPUT_BASE = "/Users/mukeshsingh/spark/db_suntory/data/raw"
    REF_DIR     = "/Users/mukeshsingh/spark/db_suntory/data/ref"

print(f"IS_DATABRICKS : {is_databricks()}")
print(f"OUTPUT_BASE   : {OUTPUT_BASE}")
print(f"REF_DIR       : {REF_DIR}")


BATCH_ID     = f"batch_{datetime.now().strftime('%Y%m%d_%H%M%S')}"
INGESTED_AT  = datetime.now(timezone.utc).isoformat()
SOURCE_FILE  = "manual_test_load"

fake = Faker()
Faker.seed(42)
random.seed(42)

os.makedirs(REF_DIR, exist_ok=True)


def write_jsonl(records: list, table_name: str, file_name: str) -> None:
    out_dir = os.path.join(OUTPUT_BASE, table_name)
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, file_name)
    with open(out_path, "w") as f:
        for rec in records:
            f.write(json.dumps(rec) + "\n")
    print(f"  OK  {out_path}  ({len(records)} records)")


def audit(source_file: str = SOURCE_FILE) -> dict:
    return {
        "_source_file": source_file,
        "_ingested_at": INGESTED_AT,
        "_batch_id":    BATCH_ID,
    }


# ===========================================================================
# 1. raw_products
# ===========================================================================
def gen_raw_products():
    catalog = [
        ("Yamazaki 12",        "Suntory Whisky",   "single malt whisky", "spirits", (43.0, 43.0)),
        ("Yamazaki 18",        "Suntory Whisky",   "single malt whisky", "spirits", (43.0, 43.0)),
        ("Hibiki Harmony",     "Suntory Whisky",   "blended whisky",     "spirits", (43.0, 43.0)),
        ("Hibiki 21",          "Suntory Whisky",   "blended whisky",     "spirits", (43.0, 43.0)),
        ("Toki",               "Suntory Whisky",   "blended whisky",     "spirits", (43.0, 43.0)),
        ("Roku Gin",           "Suntory Gin",      "gin",                "spirits", (43.0, 43.0)),
        ("Haku Vodka",         "Suntory Vodka",    "vodka",              "spirits", (40.0, 40.0)),
        ("Midori Melon",       "Suntory Liqueur",  "liqueur",            "spirits", (20.0, 21.0)),
        ("The Premium Malt's", "Suntory Beer",     "lager",              "beer",    (5.0,  5.5)),
        ("Kinmugi",            "Suntory Beer",     "happoshu",           "beer",    (4.0,  5.0)),
    ]
    volumes_ml = [200, 350, 500, 700, 750, 1000, 1750]

    records     = []
    product_ids = []

    for idx, (product_name, brand_family, subcategory, category, abv_range) in enumerate(catalog, start=1):
        for vol in random.sample(volumes_ml, k=3):
            pid = f"PRD-{str(idx).zfill(3)}-{vol}"
            abv = round(random.uniform(*abv_range), 1)
            launch = fake.date_between(start_date="-15y", end_date="-1y")
            records.append({
                "product_id":        pid,
                "sku":               f"SKU-{fake.bothify('??####').upper()}",
                "product_name":      f"{product_name} {vol}ml",
                "brand":             product_name,
                "brand_family":      brand_family,
                "category":          category,
                "subcategory":       subcategory,
                "volume_ml":         str(vol),
                "abv_pct":           str(abv),
                "country_of_origin": "Japan",
                "launch_date":       launch.strftime("%Y-%m-%d"),
                "is_active":         random.choice(["true", "true", "true", "false"]),
                **audit(),
            })
            product_ids.append(pid)

    return records, product_ids


# ===========================================================================
# 2. raw_customers
# ===========================================================================
def gen_raw_customers(n: int = 30):
    customer_types = ["retailer", "distributor", "on-trade", "ecommerce"]
    payment_terms  = ["NET30", "NET60", "NET15", "COD"]
    credit_limits  = [25000, 50000, 100000, 250000, 500000]

    country_region = {
        "US": ("United States",  "Americas"),
        "JP": ("Japan",          "Japan Domestic"),
        "GB": ("United Kingdom", "EMEA"),
        "FR": ("France",         "EMEA"),
        "AU": ("Australia",      "APAC"),
        "DE": ("Germany",        "EMEA"),
        "SG": ("Singapore",      "APAC"),
        "CN": ("China",          "APAC"),
        "CA": ("Canada",         "Americas"),
        "MX": ("Mexico",         "Americas"),
    }

    records      = []
    customer_ids = []

    locales = ["en_US", "en_GB", "fr_FR", "de_DE"]

    for i in range(1, n + 1):
        lf           = Faker(random.choice(locales))
        country_code = random.choice(list(country_region.keys()))
        country_name, region = country_region[country_code]
        cid = f"CUST-{str(i).zfill(4)}"

        records.append({
            "customer_id":     cid,
            "customer_name":   lf.company(),
            "customer_type":   random.choice(customer_types),
            "address_line1":   fake.street_address(),
            "city":            fake.city(),
            "state_province":  fake.state_abbr() if country_code == "US" else fake.city(),
            "country":         country_name,
            "region":          region,
            "postal_code":     fake.postcode(),
            "account_manager": fake.name(),
            "credit_limit":    str(random.choice(credit_limits)),
            "payment_terms":   random.choice(payment_terms),
            "is_active":       random.choice(["true", "true", "false"]),
            **audit(),
        })
        customer_ids.append(cid)

    return records, customer_ids


# ===========================================================================
# 3. raw_distribution_channels
# ===========================================================================
def gen_raw_distribution_channels():
    channels = [
        ("CH-001", "Modern Trade Supermarket",     "off-trade",  "Retail",    "Supermarket",  "APAC"),
        ("CH-002", "Specialty Liquor Retail",      "off-trade",  "Retail",    "Liquor Store", "Americas"),
        ("CH-003", "On-Premise Bar & Nightlife",   "on-trade",   "HoReCa",   "Bar",           "EMEA"),
        ("CH-004", "On-Premise Hotel & Resort",    "on-trade",   "HoReCa",   "Hotel",         "Japan Domestic"),
        ("CH-005", "Ecommerce Direct-to-Consumer", "ecommerce",  "Digital",  "D2C",           "Americas"),
        ("CH-006", "Ecommerce Marketplace",        "ecommerce",  "Digital",  "Marketplace",   "APAC"),
        ("CH-007", "Travel Retail Duty Free",      "off-trade",  "Travel",   "Airport",       "EMEA"),
        ("CH-008", "Wholesale Distributor",        "off-trade",  "Wholesale","Distributor",   "Japan Domestic"),
        ("CH-009", "Restaurant Fine Dining",       "on-trade",   "HoReCa",  "Restaurant",    "EMEA"),
        ("CH-010", "Corporate & Events",           "on-trade",   "HoReCa",  "Events",         "Americas"),
    ]

    records     = []
    channel_ids = []

    for channel_id, channel_name, channel_type, channel_group, sub_channel, region in channels:
        records.append({
            "channel_id":     channel_id,
            "channel_name":   channel_name,
            "channel_type":   channel_type,
            "channel_group":  channel_group,
            "sub_channel":    sub_channel,
            "region":         region,
            "is_active":      random.choice(["true", "true", "true", "false"]),
            "effective_date": fake.date_between(start_date="-5y", end_date="-1y").strftime("%Y-%m-%d"),
            **audit(),
        })
        channel_ids.append(channel_id)

    return records, channel_ids


# ===========================================================================
# Main
# ===========================================================================
if __name__ == "__main__":
    print(f"\nGenerating DIM test data  [batch: {BATCH_ID}]\n")

    products_recs,  product_ids  = gen_raw_products()
    customers_recs, customer_ids = gen_raw_customers(30)
    channels_recs,  channel_ids  = gen_raw_distribution_channels()

    write_jsonl(products_recs,  "raw_products",               "raw_products_001.jsonl")
    write_jsonl(customers_recs, "raw_customers",              "raw_customers_001.jsonl")
    write_jsonl(channels_recs,  "raw_distribution_channels",  "raw_distribution_channels_001.jsonl")

    # Save ID pools for referential integrity in generate_fact_data.py
    ref_path = os.path.join(REF_DIR, "dim_ids.json")
    with open(ref_path, "w") as f:
        json.dump({
            "product_ids":  product_ids,
            "customer_ids": customer_ids,
            "channel_ids":  channel_ids,
        }, f, indent=2)

    print(f"\n  OK  {ref_path}  (ID reference pool saved)")
    print(f"      products={len(product_ids)}  customers={len(customer_ids)}  channels={len(channel_ids)}")
    print("\nDone.\n")