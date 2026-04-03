/*
    mart_finance__daily_revenue
    ============================
    Daily revenue metrics for trading/finance dashboards.

    Grain: one row per day.

    Includes GMV, AOV, order counts, and rolling 30-day averages
    to support trend analysis and anomaly detection.
*/

with orders as (

    select * from {{ ref('int_orders_enriched') }}
    where order_status not in ('canceled', 'unavailable')

),

daily as (

    select
        cast(ordered_at as date)     as order_date,

        -- Volume
        count(*)                     as order_count,
        sum(item_count)              as items_sold,

        -- Revenue
        sum(order_total)             as gmv,
        sum(items_subtotal)          as product_revenue,
        sum(freight_total)           as freight_revenue,
        sum(payment_total)           as total_payments,

        -- Averages
        {{ safe_divide('sum(order_total)', 'count(*)') }} as aov,

        -- Customer mix
        count(distinct customer_unique_id) as unique_customers,

        -- Quality
        avg(review_score)            as avg_review_score,
        {{ safe_divide(
            'sum(case when is_delivered_on_time then 1 else 0 end)',
            'sum(case when delivered_at is not null then 1 else 0 end)'
        ) }} as on_time_delivery_rate

    from orders
    group by 1

),

with_rolling as (

    select
        *,

        -- Rolling 30-day metrics for trend analysis
        avg(gmv) over (
            order by order_date
            rows between 29 preceding and current row
        ) as rolling_30d_gmv,

        avg(aov) over (
            order by order_date
            rows between 29 preceding and current row
        ) as rolling_30d_aov,

        avg(order_count) over (
            order by order_date
            rows between 29 preceding and current row
        ) as rolling_30d_orders_per_day,

        -- Cumulative
        sum(gmv) over (
            order by order_date
        ) as cumulative_gmv

    from daily

)

select * from with_rolling
order by order_date
