-- ================================================================
-- SUNTORY GLOBAL SPIRITS — GOLD DDL
-- Materialized Views — pre-aggregated for BI consumption.
-- Catalog: ${catalog}  |  Schema: gold
-- Note: actual MV SQL is in gold_mvs.sql
-- ================================================================

-- ----------------------------------------------------------------
-- 1. brand_revenue_summary
--    Grain: brand × channel_type × year × month
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.gold.brand_revenue_summary (
    brand_name              STRING,
    brand_family            STRING,
    category                STRING,
    brand_origin            STRING,
    channel_type            STRING,
    channel_group           STRING,
    year                    INT,
    month_num               INT,
    month_name              STRING,
    quarter                 INT,
    order_count             BIGINT,
    total_units_sold        BIGINT,
    total_gross_revenue     DECIMAL(18,2),
    avg_unit_price          DECIMAL(15,4),
    unique_customers        BIGINT,
    currency                STRING,
    _gold_refreshed_at      TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Gold: monthly revenue and volume by brand and channel type';


-- ----------------------------------------------------------------
-- 2. channel_performance_summary
--    Grain: channel × brand_family × year × month
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.gold.channel_performance_summary (
    channel_id              STRING,
    channel_name            STRING,
    channel_type            STRING,
    channel_group           STRING,
    sub_channel             STRING,
    channel_region          STRING,
    brand_family            STRING,
    category                STRING,
    year                    INT,
    quarter                 INT,
    month_num               INT,
    month_name              STRING,
    order_count             BIGINT,
    total_units             BIGINT,
    total_revenue           DECIMAL(18,2),
    revenue_share_pct       DECIMAL(7,2),
    unique_customers        BIGINT,
    _gold_refreshed_at      TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Gold: sales performance by distribution channel';


-- ----------------------------------------------------------------
-- 3. market_volume_summary
--    Grain: country × region × brand × year × month
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.gold.market_volume_summary (
    country                 STRING,
    region                  STRING,
    state_province          STRING,
    brand_name              STRING,
    brand_family            STRING,
    category                STRING,
    year                    INT,
    quarter                 INT,
    month_num               INT,
    month_name              STRING,
    total_volume_cases      DECIMAL(15,2),
    total_volume_liters     DECIMAL(15,2),
    total_net_revenue       DECIMAL(18,2),
    total_gross_profit      DECIMAL(18,2),
    avg_market_share_pct    DECIMAL(7,2),
    avg_distribution_pct    DECIMAL(7,2),
    avg_price_per_case      DECIMAL(15,4),
    _gold_refreshed_at      TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Gold: volume and revenue by market and geography';


-- ----------------------------------------------------------------
-- 4. customer_spend_summary
--    Grain: customer × brand_family × year × quarter
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.gold.customer_spend_summary (
    customer_id             STRING,
    customer_name           STRING,
    customer_type           STRING,
    customer_region         STRING,
    country                 STRING,
    brand_family            STRING,
    category                STRING,
    year                    INT,
    quarter                 INT,
    order_count             BIGINT,
    total_units_purchased   BIGINT,
    total_spend             DECIMAL(18,2),
    avg_order_value         DECIMAL(15,2),
    revenue_per_order       DECIMAL(15,2),
    distinct_skus_bought    BIGINT,
    _gold_refreshed_at      TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Gold: customer-level spend and buying behaviour by quarter';


-- ----------------------------------------------------------------
-- 5. performance_pulse_dashboard  (DAY-1 PRIORITY)
--    Grain: market × brand × channel × year × month
-- ----------------------------------------------------------------
CREATE TABLE IF NOT EXISTS ${catalog}.gold.performance_pulse_dashboard (
    country                 STRING,
    region                  STRING,
    brand_name              STRING,
    brand_family            STRING,
    category                STRING,
    channel                 STRING,
    year                    INT,
    quarter                 INT,
    month_num               INT,
    month_name              STRING,
    month_start_date        DATE,
    -- volume
    volume_cases            DECIMAL(15,2),
    volume_liters           DECIMAL(15,2),
    -- financials
    net_revenue             DECIMAL(18,2),
    gross_profit            DECIMAL(18,2),
    gross_margin_pct        DECIMAL(7,2),
    -- market
    market_share_pct        DECIMAL(7,2),
    distribution_pct        DECIMAL(7,2),
    avg_price_per_case      DECIMAL(15,4),
    -- competition
    competitor_brand        STRING,
    competitor_share_pct    DECIMAL(7,2),
    -- growth
    mom_revenue_growth_pct  DECIMAL(7,2),
    _gold_refreshed_at      TIMESTAMP     DEFAULT current_timestamp()
)
USING DELTA
COMMENT 'Gold: Performance Pulse KPIs — Day-1 cutover BI dashboard feed';
