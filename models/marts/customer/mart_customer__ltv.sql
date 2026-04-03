/*
    mart_customer__ltv
    ====================
    Customer-level lifetime value and behavioural segmentation.

    Grain: one row per customer_unique_id.

    Design decision: Uses customer_unique_id (not customer_id) because
    the Olist dataset assigns a new customer_id per order. Without this,
    repeat customers would appear as separate individuals, breaking
    LTV and cohort analysis entirely.
*/

with orders as (

    select * from {{ ref('int_orders_enriched') }}
    where order_status not in ('canceled', 'unavailable')

),

customer_orders as (

    select
        customer_unique_id,

        -- Order history
        count(*)                            as lifetime_order_count,
        sum(order_total)                    as lifetime_revenue,
        sum(items_subtotal)                 as lifetime_product_revenue,
        sum(freight_total)                  as lifetime_freight_cost,
        sum(item_count)                     as lifetime_items_purchased,

        -- Timing
        min(ordered_at)                     as first_order_at,
        max(ordered_at)                     as most_recent_order_at,
        date_diff('day', min(ordered_at), max(ordered_at)) as customer_lifespan_days,

        -- Averages
        {{ safe_divide('sum(order_total)', 'count(*)') }} as avg_order_value,

        -- Satisfaction
        avg(review_score)                   as avg_review_score,
        count(review_score)                 as reviews_submitted,

        -- Delivery experience
        avg(days_to_deliver)                as avg_days_to_deliver,
        {{ safe_divide(
            'sum(case when is_delivered_on_time then 1 else 0 end)',
            'sum(case when delivered_at is not null then 1 else 0 end)'
        ) }} as on_time_rate,

        -- Geography (take most recent)
        last_value(customer_state) over (
            partition by customer_unique_id
            order by ordered_at
            rows between unbounded preceding and unbounded following
        ) as current_state,
        last_value(customer_city) over (
            partition by customer_unique_id
            order by ordered_at
            rows between unbounded preceding and unbounded following
        ) as current_city

    from orders
    group by customer_unique_id, customer_state, customer_city

),

deduplicated as (

    -- Dedup after window function (takes the latest geo per customer)
    select distinct
        customer_unique_id,
        lifetime_order_count,
        lifetime_revenue,
        lifetime_product_revenue,
        lifetime_freight_cost,
        lifetime_items_purchased,
        first_order_at,
        most_recent_order_at,
        customer_lifespan_days,
        avg_order_value,
        avg_review_score,
        reviews_submitted,
        avg_days_to_deliver,
        on_time_rate,
        current_state,
        current_city,

        -- Cohort
        date_trunc('month', first_order_at) as acquisition_cohort,

        -- Segmentation
        case
            when lifetime_order_count >= 3 then 'champion'
            when lifetime_order_count = 2  then 'repeat'
            else 'one_time'
        end as customer_segment,

        case
            when lifetime_revenue >= 500 then 'high'
            when lifetime_revenue >= 150 then 'medium'
            else 'low'
        end as revenue_tier

    from customer_orders

)

select * from deduplicated
