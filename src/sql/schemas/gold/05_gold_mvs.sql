-- ================================================================
-- SUNTORY GLOBAL SPIRITS — SILVER → GOLD MATERIALIZED VIEWS
-- All MVs filter SCD2 dims on __END_AT IS NULL (current row only)
-- Placeholders: {C} = catalog, {S} = silver schema, {G} = gold schema
-- ================================================================


-- ----------------------------------------------------------------
-- 1. brand_revenue_summary
--    Grain: brand × channel_type × year × month
--    Source facts: fact_sales
-- ----------------------------------------------------------------
CREATE OR REPLACE MATERIALIZED VIEW {C}.{G}.brand_revenue_summary
COMMENT 'Gold: monthly revenue and volume by brand and channel type'
AS
SELECT
    b.brand_name,
    b.brand_family,
    b.category,
    b.country_of_origin                                 AS brand_origin,
    ch.channel_type,
    ch.channel_group,
    d.year,
    d.month_of_year                                     AS month_num,
    d.month_name,
    d.quarter,
    COUNT(DISTINCT fs.order_id)                         AS order_count,
    SUM(fs.quantity)                                    AS total_units_sold,
    ROUND(SUM(fs.gross_revenue), 2)                     AS total_gross_revenue,
    ROUND(AVG(fs.unit_price), 4)                        AS avg_unit_price,
    COUNT(DISTINCT fs.customer_sk)                      AS unique_customers,
    fs.currency
FROM      {C}.{S}.fact_sales               fs
JOIN      {C}.{S}.d_product                p   ON fs.product_sk    = p.product_sk
                                               AND p.__END_AT IS NULL
JOIN      {C}.{S}.d_brand                  b   ON p.brand          = b.brand_id
                                               AND b.__END_AT IS NULL
JOIN      {C}.{S}.d_channel                ch  ON fs.channel_sk    = ch.channel_sk
                                               AND ch.__END_AT IS NULL
JOIN      {C}.{S}.d_date                   d   ON fs.order_date_sk = d.date_sk
GROUP BY
    b.brand_name, b.brand_family, b.category, b.country_of_origin,
    ch.channel_type, ch.channel_group,
    d.year, d.month_of_year, d.month_name, d.quarter,
    fs.currency;


-- ----------------------------------------------------------------
-- 2. channel_performance_summary
--    Grain: channel × brand_family × year × month
--    Source facts: fact_sales
-- ----------------------------------------------------------------
CREATE OR REPLACE MATERIALIZED VIEW {C}.{G}.channel_performance_summary
COMMENT 'Gold: sales performance by distribution channel'
AS
SELECT
    ch.channel_id,
    ch.channel_name,
    ch.channel_type,
    ch.channel_group,
    ch.sub_channel,
    ch.region                                           AS channel_region,
    b.brand_family,
    b.category,
    d.year,
    d.quarter,
    d.month_of_year                                     AS month_num,
    d.month_name,
    COUNT(DISTINCT fs.order_id)                         AS order_count,
    SUM(fs.quantity)                                    AS total_units,
    ROUND(SUM(fs.gross_revenue), 2)                     AS total_revenue,
    ROUND(
        SUM(fs.gross_revenue)
        / NULLIF(SUM(SUM(fs.gross_revenue))
                 OVER (PARTITION BY d.year, d.month_of_year), 0) * 100
    , 2)                                                AS revenue_share_pct,
    COUNT(DISTINCT fs.customer_sk)                      AS unique_customers
FROM      {C}.{S}.fact_sales               fs
JOIN      {C}.{S}.d_channel                ch  ON fs.channel_sk    = ch.channel_sk
                                               AND ch.__END_AT IS NULL
JOIN      {C}.{S}.d_product                p   ON fs.product_sk    = p.product_sk
                                               AND p.__END_AT IS NULL
JOIN      {C}.{S}.d_brand                  b   ON p.brand          = b.brand_id
                                               AND b.__END_AT IS NULL
JOIN      {C}.{S}.d_date                   d   ON fs.order_date_sk = d.date_sk
GROUP BY
    ch.channel_id, ch.channel_name, ch.channel_type,
    ch.channel_group, ch.sub_channel, ch.region,
    b.brand_family, b.category,
    d.year, d.quarter, d.month_of_year, d.month_name;


-- ----------------------------------------------------------------
-- 3. market_volume_summary
--    Grain: country × region × brand × year × month
--    Source facts: fact_market_performance
-- ----------------------------------------------------------------
CREATE OR REPLACE MATERIALIZED VIEW {C}.{G}.market_volume_summary
COMMENT 'Gold: volume and revenue by market and geography'
AS
SELECT
    g.country,
    g.region,
    g.state_province,
    b.brand_name,
    b.brand_family,
    b.category,
    d.year,
    d.quarter,
    d.month_of_year                                     AS month_num,
    d.month_name,
    ROUND(SUM(fmp.volume_cases),  2)                    AS total_volume_cases,
    ROUND(SUM(fmp.volume_liters), 2)                    AS total_volume_liters,
    ROUND(SUM(fmp.net_revenue),   2)                    AS total_net_revenue,
    ROUND(SUM(fmp.gross_profit),  2)                    AS total_gross_profit,
    ROUND(AVG(fmp.market_share_pct) * 100, 2)           AS avg_market_share_pct,
    ROUND(AVG(fmp.distribution_pct) * 100, 2)           AS avg_distribution_pct,
    ROUND(AVG(fmp.price_per_case),  4)                  AS avg_price_per_case
FROM      {C}.{S}.fact_market_performance  fmp
JOIN      {C}.{S}.d_brand                  b   ON fmp.brand_sk       = b.brand_sk
                                               AND b.__END_AT IS NULL
JOIN      {C}.{S}.d_geography              g   ON fmp.geo_sk          = g.geo_sk
                                               AND g.__END_AT IS NULL
JOIN      {C}.{S}.d_date                   d   ON fmp.report_date_sk  = d.date_sk
GROUP BY
    g.country, g.region, g.state_province,
    b.brand_name, b.brand_family, b.category,
    d.year, d.quarter, d.month_of_year, d.month_name;


-- ----------------------------------------------------------------
-- 4. customer_spend_summary
--    Grain: customer × brand_family × year × quarter
--    Source facts: fact_sales
-- ----------------------------------------------------------------
CREATE OR REPLACE MATERIALIZED VIEW {C}.{G}.customer_spend_summary
COMMENT 'Gold: customer-level spend and buying behaviour by quarter'
AS
SELECT
    c.customer_id,
    c.customer_name,
    c.customer_type,
    c.region                                            AS customer_region,
    c.country,
    b.brand_family,
    b.category,
    d.year,
    d.quarter,
    COUNT(DISTINCT fs.order_id)                         AS order_count,
    SUM(fs.quantity)                                    AS total_units_purchased,
    ROUND(SUM(fs.gross_revenue),  2)                    AS total_spend,
    ROUND(AVG(fs.gross_revenue),  2)                    AS avg_order_value,
    ROUND(SUM(fs.gross_revenue)
          / NULLIF(COUNT(DISTINCT fs.order_id), 0), 2)  AS revenue_per_order,
    COUNT(DISTINCT p.product_id)                        AS distinct_skus_bought
FROM      {C}.{S}.fact_sales               fs
JOIN      {C}.{S}.d_customer               c   ON fs.customer_sk   = c.customer_sk
                                               AND c.__END_AT IS NULL
JOIN      {C}.{S}.d_product                p   ON fs.product_sk    = p.product_sk
                                               AND p.__END_AT IS NULL
JOIN      {C}.{S}.d_brand                  b   ON p.brand          = b.brand_id
                                               AND b.__END_AT IS NULL
JOIN      {C}.{S}.d_date                   d   ON fs.order_date_sk = d.date_sk
GROUP BY
    c.customer_id, c.customer_name, c.customer_type,
    c.region, c.country,
    b.brand_family, b.category,
    d.year, d.quarter;


-- ----------------------------------------------------------------
-- 5. performance_pulse_dashboard  (DAY-1 PRIORITY)
--    Grain: country × brand × channel × year × month
--    Source facts: fact_market_performance
-- ----------------------------------------------------------------
CREATE OR REPLACE MATERIALIZED VIEW {C}.{G}.performance_pulse_dashboard
COMMENT 'Gold: Performance Pulse KPIs — Day-1 cutover BI dashboard feed'
AS
SELECT
    g.country,
    g.region,
    b.brand_name,
    b.brand_family,
    b.category,
    fmp.channel,
    d.year,
    d.quarter,
    d.month_of_year                                     AS month_num,
    d.month_name,
    d.month_start_date,
    -- volume
    ROUND(SUM(fmp.volume_cases),  2)                    AS volume_cases,
    ROUND(SUM(fmp.volume_liters), 2)                    AS volume_liters,
    -- financials
    ROUND(SUM(fmp.net_revenue),  2)                     AS net_revenue,
    ROUND(SUM(fmp.gross_profit), 2)                     AS gross_profit,
    ROUND(SUM(fmp.gross_profit)
          / NULLIF(SUM(fmp.net_revenue), 0) * 100, 2)   AS gross_margin_pct,
    -- market metrics
    ROUND(AVG(fmp.market_share_pct)  * 100, 2)          AS market_share_pct,
    ROUND(AVG(fmp.distribution_pct)  * 100, 2)          AS distribution_pct,
    ROUND(AVG(fmp.price_per_case),   4)                 AS avg_price_per_case,
    -- competition
    fmp.competitor_brand,
    ROUND(AVG(fmp.competitor_share_pct) * 100, 2)       AS competitor_share_pct,
    -- MoM revenue growth %
    ROUND(
        (  SUM(fmp.net_revenue)
         - LAG(SUM(fmp.net_revenue))
               OVER (PARTITION BY g.country, b.brand_name, fmp.channel
                     ORDER BY d.year, d.month_of_year)
        ) / NULLIF(
              LAG(SUM(fmp.net_revenue))
                  OVER (PARTITION BY g.country, b.brand_name, fmp.channel
                        ORDER BY d.year, d.month_of_year)
            , 0) * 100
    , 2)                                                AS mom_revenue_growth_pct
FROM      {C}.{S}.fact_market_performance  fmp
JOIN      {C}.{S}.d_brand                  b   ON fmp.brand_sk       = b.brand_sk
                                               AND b.__END_AT IS NULL
JOIN      {C}.{S}.d_geography              g   ON fmp.geo_sk          = g.geo_sk
                                               AND g.__END_AT IS NULL
JOIN      {C}.{S}.d_date                   d   ON fmp.report_date_sk  = d.date_sk
GROUP BY
    g.country, g.region,
    b.brand_name, b.brand_family, b.category,
    fmp.channel, fmp.competitor_brand,
    d.year, d.quarter, d.month_of_year, d.month_name, d.month_start_date;
