/*
    int_order_items_enriched
    =========================
    Line-item-level fact table enriched with product, category, and clothing dimensions.

    Grain: one row per order line item.

    Unlike int_orders_enriched (which is order-grain), this model preserves
    the item grain so downstream marts can analyse at the product/category/department level.

    Design decision: We join the seed_category_mapping here rather than in each mart,
    keeping the DRY principle. This is the single place where raw Olist categories
    get translated into Passenger-relevant departments and seasons.
*/

with items as (

    select * from {{ ref('stg_olist__order_items') }}

),

orders as (

    select * from {{ ref('stg_olist__orders') }}

),

products as (

    select * from {{ ref('stg_olist__products') }}

),

customers as (

    select * from {{ ref('stg_olist__customers') }}

),

category_mapping as (

    select * from {{ ref('seed_category_mapping') }}

),

market_mapping as (

    select * from {{ ref('seed_market_mapping') }}

),

final as (

    select
        -- Identifiers
        i.order_id,
        i.product_id,
        i.seller_id,
        i.item_sequence,
        o.order_status,

        -- Customer
        c.customer_unique_id,
        c.state                         as customer_state,

        -- Market dimensions (simulating Passenger's international structure)
        coalesce(mm.market_region, 'unknown')   as market_region,
        coalesce(mm.market_name, 'Unknown')     as market_name,
        coalesce(mm.currency_code, 'BRL')       as currency_code,
        coalesce(mm.is_domestic, true)           as is_domestic,

        -- Product dimensions
        p.category_name,
        coalesce(cm.department, 'other')         as department,
        coalesce(cm.collection_season, 'all_season') as collection_season,
        coalesce(cm.is_seasonal, false)          as is_seasonal,
        coalesce(cm.typical_margin_pct, 40)      as typical_margin_pct,

        -- Timing
        o.ordered_at,
        o.delivered_at,
        o.estimated_delivery_at,

        -- Derived season from order date (for seasonal trading analysis)
        case
            when extract(month from o.ordered_at) in (3, 4, 5, 6, 7, 8)
                then 'spring_summer'
            when extract(month from o.ordered_at) in (9, 10, 11, 12, 1, 2)
                then 'autumn_winter'
        end as order_season,

        -- Collection tag (simulates SS17, AW17 etc)
        case
            when extract(month from o.ordered_at) in (3, 4, 5, 6, 7, 8)
                then 'SS' || right(cast(extract(year from o.ordered_at) as varchar), 2)
            else 'AW' || right(cast(extract(year from o.ordered_at) as varchar), 2)
        end as collection_tag,

        -- Financials
        i.item_price,
        i.freight_value,
        i.item_total,

        -- Estimated margin (simulated)
        round(i.item_price * coalesce(cm.typical_margin_pct, 40) / 100, 2) as estimated_margin,

        -- Return proxy: in the Olist dataset, canceled/unavailable orders
        -- and low review scores are the best proxy for returns.
        -- In production at Passenger, this would come from Shopify refund data.
        case
            when o.order_status in ('canceled', 'unavailable') then true
            else false
        end as is_returned

    from items i
    inner join orders o
        on i.order_id = o.order_id
    left join products p
        on i.product_id = p.product_id
    left join customers c
        on o.customer_id = c.customer_id
    left join category_mapping cm
        on p.category_name = cm.category_name
    left join market_mapping mm
        on c.state = mm.state

)

select * from final
