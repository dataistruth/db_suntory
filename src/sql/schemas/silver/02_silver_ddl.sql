-- ================================================================
-- SUNTORY GLOBAL SPIRITS — SILVER DDL
-- Typed, conformed, surrogate-keyed tables.
-- Dims use SCD Type 2 (__START_AT / __END_AT managed by DLT).
-- Catalog: ${catalog}  |  Schema: silver
-- ================================================================

-- ----------------------------------------------------------------
-- DIMENSION 1: d_product  (SCD Type 2)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.silver.d_product (
    -- surrogate key (MD5 hash — managed by DLT apply_changes)
    product_sk              STRING        NOT NULL,
    -- natural key
    product_id              STRING        NOT NULL,
    sku                     STRING,
    -- attributes
    product_name            STRING,
    brand                   STRING,
    brand_family            STRING,
    category                STRING,
    subcategory             STRING,
    volume_ml               INT,
    abv_pct                 DECIMAL(5,2),
    country_of_origin       STRING,
    launch_date             DATE,
    is_active               BOOLEAN,
    -- SCD2 cols (populated by DLT apply_changes)
    __START_AT              TIMESTAMP,
    __END_AT                TIMESTAMP,    -- NULL = current record
    -- audit
    _silver_loaded_at       TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Silver: product dimension — SCD Type 2'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- DIMENSION 2: d_customer  (SCD Type 2)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.silver.d_customer (
    customer_sk             STRING        NOT NULL,
    customer_id             STRING        NOT NULL,
    -- attributes
    customer_name           STRING,
    customer_type           STRING,
    city                    STRING,
    state_province          STRING,
    country                 STRING,
    region                  STRING,
    postal_code             STRING,
    account_manager         STRING,
    credit_limit            DECIMAL(15,2),
    payment_terms           STRING,
    is_active               BOOLEAN,
    -- SCD2
    __START_AT              TIMESTAMP,
    __END_AT                TIMESTAMP,
    _silver_loaded_at       TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Silver: customer dimension — SCD Type 2'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- DIMENSION 3: d_channel  (SCD Type 2)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.silver.d_channel (
    channel_sk              STRING        NOT NULL,
    channel_id              STRING        NOT NULL,
    -- attributes
    channel_name            STRING,
    channel_type            STRING,
    channel_group           STRING,
    sub_channel             STRING,
    region                  STRING,
    is_active               BOOLEAN,
    effective_date          DATE,
    -- SCD2
    __START_AT              TIMESTAMP,
    __END_AT                TIMESTAMP,
    _silver_loaded_at       TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Silver: distribution channel dimension — SCD Type 2'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- DIMENSION 4: d_brand  (SCD Type 2 — derived from d_product)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.silver.d_brand (
    brand_sk                STRING        NOT NULL,
    brand_id                STRING        NOT NULL,   -- same as brand name (natural key)
    -- attributes
    brand_name              STRING,
    brand_family            STRING,
    category                STRING,
    country_of_origin       STRING,
    -- SCD2
    __START_AT              TIMESTAMP,
    __END_AT                TIMESTAMP,
    _silver_loaded_at       TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Silver: brand dimension — SCD Type 2 — derived from raw_products'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- DIMENSION 5: d_date  (static, no SCD)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.silver.d_date (
    date_sk                 INT           NOT NULL,   -- YYYYMMDD integer
    date_id                 INT,
    full_date               DATE,
    -- components
    year                    INT,
    quarter                 INT,
    month_of_year           INT,
    month_name              STRING,
    month_short_name        STRING,
    week_of_year            INT,
    day_of_month            INT,
    day_of_week             INT,
    day_name                STRING,
    -- flags
    is_weekend              BOOLEAN,
    is_month_end            BOOLEAN,
    is_quarter_end          BOOLEAN,
    is_year_end             BOOLEAN,
    -- helpers
    month_start_date        DATE,
    quarter_start_date      DATE,
    year_start_date         DATE,
    -- audit
    _silver_loaded_at       TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Silver: date dimension — 2015 to 2030'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- DIMENSION 6: d_geography  (SCD Type 2 — derived from customers)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.silver.d_geography (
    geo_sk                  STRING        NOT NULL,
    geo_id                  STRING        NOT NULL,   -- MD5(country|region|state)
    -- attributes
    country                 STRING,
    region                  STRING,
    state_province          STRING,
    -- SCD2
    __START_AT              TIMESTAMP,
    __END_AT                TIMESTAMP,
    _silver_loaded_at       TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Silver: geography dimension — SCD Type 2'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- DIMENSION 7: d_promotion  (SCD Type 1 — flat, no history)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.silver.d_promotion (
    promo_sk                STRING        NOT NULL,
    promo_id                STRING        NOT NULL,
    -- attributes
    promo_code              STRING,
    promo_type              STRING,
    promo_status            STRING,
    -- audit
    _silver_loaded_at       TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Silver: promotion dimension — SCD Type 1'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- FACT 1: fact_sales  (grain: one row per order line)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.silver.fact_sales (
    -- surrogate key
    sales_sk                STRING        NOT NULL,
    -- natural key
    order_id                STRING        NOT NULL,
    order_line_id           STRING,
    -- foreign keys (surrogate)
    product_sk              STRING,
    customer_sk             STRING,
    channel_sk              STRING,
    order_date_sk           INT,
    -- measures
    quantity                INT,
    unit_price              DECIMAL(15,4),
    gross_revenue           DECIMAL(18,4),
    currency                STRING,
    -- attributes
    order_status            STRING,
    region                  STRING,
    country                 STRING,
    -- audit
    _ingested_at            TIMESTAMP,
    _silver_loaded_at       TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Silver: sales fact — grain: order line — SK lookups from all dims'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- FACT 2: fact_market_performance  (grain: brand × market × date)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.silver.fact_market_performance (
    -- surrogate key
    perf_sk                 STRING        NOT NULL,
    -- natural key
    record_id               STRING        NOT NULL,
    -- foreign keys (surrogate)
    brand_sk                STRING,
    geo_sk                  STRING,
    report_date_sk          INT,
    -- dimensions (denorm for BI convenience)
    channel                 STRING,
    competitor_brand        STRING,
    -- volume measures
    volume_cases            DECIMAL(15,2),
    volume_liters           DECIMAL(15,2),
    -- financial measures
    net_revenue             DECIMAL(18,4),
    gross_profit            DECIMAL(18,4),
    -- market measures
    market_share_pct        DECIMAL(7,4),
    distribution_pct        DECIMAL(7,4),
    price_per_case          DECIMAL(15,4),
    competitor_share_pct    DECIMAL(7,4),
    -- audit
    _ingested_at            TIMESTAMP,
    _silver_loaded_at       TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Silver: market performance fact — Performance Pulse — grain: brand × market × date'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');
