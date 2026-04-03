/*
    mart_trading__seasonal_performance
    ====================================
    Seasonal collection performance — the way clothing brands actually think about time.

    Grain: one row per (collection_tag × department).

    Why this matters for Passenger:
    ────────────────────────────────
    Outdoor clothing brands plan in seasons, not calendar months. A buyer needs to know:
    "How did SS25 outerwear perform vs SS24?" not "How did June do?"

    This model answers the core trading questions:
      - Which departments are growing season-over-season?
      - What's the sell-through trajectory for the current collection?
      - Which seasonal categories over- or under-performed?
      - Where should we invest buying budget for the next season?

    In production, collection_tag would come from Shopify product metafields.
    Here we derive it from order date as a simulation.
*/

with items as (

    select * from {{ ref('int_order_items_enriched') }}
    where not is_returned

),

collection_department as (

    select
        collection_tag,
        order_season,
        department,
        is_seasonal,

        -- Volume
        count(*)                             as units_sold,
        count(distinct order_id)             as order_count,
        count(distinct product_id)           as unique_skus,
        count(distinct customer_unique_id)   as unique_customers,

        -- Revenue
        sum(item_price)                      as gross_revenue,
        sum(freight_value)                   as freight_revenue,
        sum(item_total)                      as total_revenue,
        {{ safe_divide('sum(item_price)', 'count(*)') }} as avg_unit_price,
        {{ safe_divide('sum(item_total)', 'count(distinct order_id)') }} as avg_order_value,

        -- Estimated margin
        sum(estimated_margin)                as estimated_gross_margin,
        {{ safe_divide('sum(estimated_margin)', 'sum(item_price)') }} as margin_rate,

        -- Time bounds
        min(ordered_at)                      as season_start,
        max(ordered_at)                      as season_end,
        date_diff('day', min(ordered_at), max(ordered_at)) as season_duration_days

    from items
    group by 1, 2, 3, 4

),

-- Calculate season-over-season for comparable periods (SS vs SS, AW vs AW)
with_yoy as (

    select
        cd.*,

        -- Revenue share within collection
        {{ safe_divide(
            'cd.total_revenue',
            'sum(cd.total_revenue) over (partition by cd.collection_tag)'
        ) }} as revenue_share_in_collection,

        -- Rank departments within each collection by revenue
        row_number() over (
            partition by cd.collection_tag
            order by cd.total_revenue desc
        ) as department_rank,

        -- Year-over-year comparison (SS25 vs SS24, AW25 vs AW24)
        lag(cd.total_revenue) over (
            partition by cd.department, cd.order_season
            order by cd.collection_tag
        ) as prev_year_revenue,

        lag(cd.units_sold) over (
            partition by cd.department, cd.order_season
            order by cd.collection_tag
        ) as prev_year_units

    from collection_department cd

)

select
    *,

    -- Season-over-season growth rates
    {{ safe_divide(
        'total_revenue - prev_year_revenue',
        'prev_year_revenue'
    ) }} as revenue_growth_rate,

    {{ safe_divide(
        'units_sold - prev_year_units',
        'prev_year_units'
    ) }} as units_growth_rate

from with_yoy
order by collection_tag desc, total_revenue desc
