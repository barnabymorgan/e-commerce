/*
    mart_operations__returns
    =========================
    Returns analysis by department, market, and delivery experience.

    Grain: one row per department (with nested breakdowns available via CTEs).

    Why this matters for Passenger:
    ────────────────────────────────
    Clothing e-commerce has return rates of 20-40%, far higher than other categories.
    Every return destroys margin: the item needs inspecting, repackaging, restocking,
    and often gets marked down. For an outdoor DTC brand doing ~£100M GMV, even a
    1% reduction in return rate can mean hundreds of thousands in saved margin.

    Returns in clothing are driven by:
      - Size issues (wrong fit) — the #1 reason
      - Product not matching expectations (colour, material, quality)
      - Delivery problems (late, damaged)

    The Olist dataset doesn't have explicit return data, so we use two proxies:
      1. order_status in ('canceled', 'unavailable') → order-level cancellation
      2. review_score <= 2 → strong dissatisfaction signal (likely return trigger)

    In production at Passenger, this would use Shopify refund/return data directly.
*/

with items as (

    select * from {{ ref('int_order_items_enriched') }}

),

reviews as (

    select * from {{ ref('stg_olist__reviews') }}

),

items_with_reviews as (

    select
        i.*,
        r.review_score,
        case
            when r.review_score <= 2 then true
            else false
        end as is_dissatisfied,
        case
            when i.delivered_at is not null
                and i.delivered_at > i.estimated_delivery_at then true
            else false
        end as was_late_delivery

    from items i
    left join reviews r
        on i.order_id = r.order_id

),

-- ── Department-level return metrics ────────────────
department_returns as (

    select
        department,
        collection_season,

        -- Volume
        count(*)                                    as total_units,
        sum(case when is_returned then 1 else 0 end)  as returned_units,
        sum(case when is_dissatisfied then 1 else 0 end) as dissatisfied_units,

        -- Return rate
        {{ safe_divide(
            'sum(case when is_returned then 1 else 0 end)',
            'count(*)'
        ) }} as return_rate,

        -- Dissatisfaction rate (proxy for return intent)
        {{ safe_divide(
            'sum(case when is_dissatisfied then 1 else 0 end)',
            'sum(case when review_score is not null then 1 else 0 end)'
        ) }} as dissatisfaction_rate,

        -- Revenue impact
        sum(item_price)                              as gross_revenue,
        sum(case when is_returned then item_price else 0 end) as returned_revenue,
        sum(case when not is_returned then item_price else 0 end) as net_revenue,

        -- Margin impact
        sum(estimated_margin)                        as gross_estimated_margin,
        sum(case when is_returned then estimated_margin else 0 end) as lost_margin_from_returns,
        sum(case when not is_returned then estimated_margin else 0 end) as net_estimated_margin,

        -- Delivery experience (a key return driver)
        {{ safe_divide(
            'sum(case when was_late_delivery then 1 else 0 end)',
            'sum(case when delivered_at is not null then 1 else 0 end)'
        ) }} as late_delivery_rate,

        -- Return rate for late vs on-time deliveries
        {{ safe_divide(
            'sum(case when was_late_delivery and is_returned then 1 else 0 end)',
            'sum(case when was_late_delivery then 1 else 0 end)'
        ) }} as return_rate_late_delivery,

        {{ safe_divide(
            'sum(case when not was_late_delivery and is_returned then 1 else 0 end)',
            'sum(case when not was_late_delivery then 1 else 0 end)'
        ) }} as return_rate_on_time_delivery,

        -- Average review score
        avg(review_score)                            as avg_review_score

    from items_with_reviews
    group by 1, 2

),

-- ── Market-level return analysis ───────────────────
market_returns as (

    select
        market_name,
        is_domestic,
        count(*)                                       as total_units,
        sum(case when is_returned then 1 else 0 end)  as returned_units,
        {{ safe_divide(
            'sum(case when is_returned then 1 else 0 end)',
            'count(*)'
        ) }} as return_rate,
        sum(case when is_returned then item_price else 0 end) as returned_revenue,
        avg(review_score)                              as avg_review_score

    from items_with_reviews
    group by 1, 2

)

-- Final output: department-level (primary grain) with market context
select
    dr.*,

    -- Flag high-return departments (above overall average)
    case
        when dr.return_rate > (
            select {{ safe_divide(
                'sum(case when is_returned then 1 else 0 end)',
                'count(*)'
            ) }}
            from items_with_reviews
        ) then true
        else false
    end as is_above_avg_return_rate,

    -- Revenue at risk: if this department's return rate matched the best department
    dr.returned_revenue - (
        dr.total_units * (
            select min(return_rate)
            from department_returns
            where return_rate > 0
        ) * {{ safe_divide('dr.returned_revenue', 'dr.returned_units') }}
    ) as recoverable_revenue_estimate

from department_returns dr
order by dr.return_rate desc
