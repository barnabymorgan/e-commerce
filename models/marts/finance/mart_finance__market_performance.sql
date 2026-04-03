/*
    mart_finance__market_performance
    ==================================
    Market-level performance metrics for international trading analysis.

    Grain: one row per (market_region × month).

    Why this matters for Passenger:
    ────────────────────────────────
    Passenger grew international sales from 1% to 40% of revenue in two years.
    That kind of growth requires granular market-level analytics:
      - Which markets are scaling fastest?
      - Is international AOV higher or lower than domestic?
      - Are new markets acquiring customers efficiently?
      - How does delivery experience differ by market (affecting returns and repeat rates)?

    This model would power the "International" tab on a trading dashboard,
    letting the team track each market's contribution and health.

    In production, market_region would come from Shopify Markets configuration
    and the order's shipping country. Here we simulate it from customer state.
*/

with items as (

    select * from {{ ref('int_order_items_enriched') }}
    where not is_returned

),

orders_enriched as (

    select * from {{ ref('int_orders_enriched') }}
    where order_status not in ('canceled', 'unavailable')

),

-- Get market info at order level from items
order_market as (

    select distinct
        order_id,
        market_region,
        market_name,
        currency_code,
        is_domestic

    from items

),

-- Monthly market metrics
market_monthly as (

    select
        om.market_region,
        om.market_name,
        om.currency_code,
        om.is_domestic,
        date_trunc('month', oe.ordered_at)       as order_month,

        -- Volume
        count(distinct oe.order_id)               as order_count,
        count(distinct oe.customer_unique_id)     as unique_customers,

        -- Revenue
        sum(oe.order_total)                       as gmv,
        sum(oe.items_subtotal)                    as product_revenue,
        sum(oe.freight_total)                     as freight_revenue,
        {{ safe_divide('sum(oe.order_total)', 'count(distinct oe.order_id)') }} as aov,

        -- Customer metrics
        count(distinct case
            when oe.customer_unique_id in (
                select customer_unique_id
                from orders_enriched
                group by 1
                having count(*) = 1
            ) then oe.customer_unique_id
        end) as new_customers,

        -- Quality
        avg(oe.review_score)                      as avg_review_score,
        avg(oe.days_to_deliver)                   as avg_days_to_deliver,
        {{ safe_divide(
            'sum(case when oe.is_delivered_on_time then 1 else 0 end)',
            'sum(case when oe.delivered_at is not null then 1 else 0 end)'
        ) }} as on_time_delivery_rate,

        -- Payment
        {{ safe_divide(
            'sum(case when oe.has_credit_card = 1 then 1 else 0 end)',
            'count(distinct oe.order_id)'
        ) }} as credit_card_rate,
        avg(oe.max_installments)                  as avg_installments

    from orders_enriched oe
    inner join order_market om
        on oe.order_id = om.order_id
    group by 1, 2, 3, 4, 5

),

with_growth as (

    select
        mm.*,

        -- Market share of total GMV
        {{ safe_divide(
            'mm.gmv',
            'sum(mm.gmv) over (partition by mm.order_month)'
        ) }} as gmv_share,

        -- International vs domestic split
        {{ safe_divide(
            'sum(case when not mm.is_domestic then mm.gmv else 0 end) over (partition by mm.order_month)',
            'sum(mm.gmv) over (partition by mm.order_month)'
        ) }} as international_revenue_share,

        -- Month-over-month growth
        lag(mm.gmv) over (
            partition by mm.market_region
            order by mm.order_month
        ) as prev_month_gmv,

        lag(mm.order_count) over (
            partition by mm.market_region
            order by mm.order_month
        ) as prev_month_orders,

        -- Same-market YoY
        lag(mm.gmv, 12) over (
            partition by mm.market_region
            order by mm.order_month
        ) as yoy_gmv

    from market_monthly mm

)

select
    *,

    -- Growth rates
    {{ safe_divide('gmv - prev_month_gmv', 'prev_month_gmv') }} as mom_growth_rate,
    {{ safe_divide('gmv - yoy_gmv', 'yoy_gmv') }} as yoy_growth_rate,

    -- New customer share
    {{ safe_divide('new_customers', 'unique_customers') }} as new_customer_rate

from with_growth
order by order_month desc, gmv desc
