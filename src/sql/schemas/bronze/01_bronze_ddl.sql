-- ================================================================
-- SUNTORY GLOBAL SPIRITS — BRONZE DDL
-- Raw as-landed tables. No casting, no transforms.
-- All columns STRING except audit timestamps.
-- Catalog: ${catalog}  |  Schema: bronze
-- ================================================================

-- ----------------------------------------------------------------
-- 1. raw_sales_orders  (SAP ERP)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.bronze.raw_sales_orders (
    -- natural keys
    order_id                STRING,
    order_line_id           STRING,
    -- references
    customer_id             STRING,
    product_id              STRING,
    channel_id              STRING,
    -- measures
    order_date              STRING,
    quantity                STRING,
    unit_price              STRING,
    currency                STRING,
    -- attributes
    sales_org               STRING,
    distribution_channel    STRING,
    order_status            STRING,
    region                  STRING,
    country                 STRING,
    -- audit
    _source_file            STRING,
    _ingested_at            TIMESTAMP  DEFAULT current_timestamp(),
    _batch_id               STRING
)
USING DELTA
COMMENT 'Bronze: raw SAP sales orders as-landed'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- 2. raw_products  (ERP product master)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.bronze.raw_products (
    -- natural keys
    product_id              STRING,
    sku                     STRING,
    -- attributes
    product_name            STRING,
    brand                   STRING,
    brand_family            STRING,
    category                STRING,       -- spirits / wine / beer
    subcategory             STRING,       -- whisky / gin / vodka
    volume_ml               STRING,
    abv_pct                 STRING,       -- alcohol by volume %
    country_of_origin       STRING,
    launch_date             STRING,
    is_active               STRING,
    -- audit
    _source_file            STRING,
    _ingested_at            TIMESTAMP  DEFAULT current_timestamp(),
    _batch_id               STRING
)
USING DELTA
COMMENT 'Bronze: raw product master from ERP'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- 3. raw_customers  (flat file — CRM / distributor master)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.bronze.raw_customers (
    -- natural keys
    customer_id             STRING,
    -- attributes
    customer_name           STRING,
    customer_type           STRING,       -- retailer / distributor / on-trade
    address_line1           STRING,
    city                    STRING,
    state_province          STRING,
    country                 STRING,
    region                  STRING,
    postal_code             STRING,
    account_manager         STRING,
    credit_limit            STRING,
    payment_terms           STRING,
    is_active               STRING,
    -- audit
    _source_file            STRING,
    _ingested_at            TIMESTAMP  DEFAULT current_timestamp(),
    _batch_id               STRING
)
USING DELTA
COMMENT 'Bronze: raw customer master from flat file'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- 4. raw_market_performance  (Performance Pulse — Day-1 priority)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.bronze.raw_market_performance (
    -- natural keys
    record_id               STRING,
    -- references
    brand                   STRING,
    market                  STRING,
    channel                 STRING,
    -- measures
    report_date             STRING,
    volume_cases            STRING,
    volume_liters           STRING,
    net_revenue             STRING,
    gross_profit            STRING,
    market_share_pct        STRING,
    distribution_pct        STRING,
    price_per_case          STRING,
    -- competition
    competitor_brand        STRING,
    competitor_share_pct    STRING,
    -- audit
    _source_file            STRING,
    _ingested_at            TIMESTAMP  DEFAULT current_timestamp(),
    _batch_id               STRING
)
USING DELTA
COMMENT 'Bronze: Performance Pulse feed — Day-1 cutover priority'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');


-- ----------------------------------------------------------------
-- 5. raw_distribution_channels  (flat file)
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.bronze.raw_distribution_channels (
    -- natural keys
    channel_id              STRING,
    -- attributes
    channel_name            STRING,
    channel_type            STRING,       -- on-trade / off-trade / ecommerce
    channel_group           STRING,
    sub_channel             STRING,
    region                  STRING,
    is_active               STRING,
    effective_date          STRING,
    -- audit
    _source_file            STRING,
    _ingested_at            TIMESTAMP  DEFAULT current_timestamp(),
    _batch_id               STRING
)
USING DELTA
COMMENT 'Bronze: distribution channel master from flat file'
TBLPROPERTIES ('delta.enableChangeDataFeed' = 'true');
