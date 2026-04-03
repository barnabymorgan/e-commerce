/*
    mart_product__performance
    ==========================
    Product-category-level performance metrics.

    Grain: one row per product category.

    Note: we use category_name rather than product_id as the grain because
    the Olist dataset has ~33k unique products but only ~74 categories,
    making category the more useful analytical dimension for dashboards.
    A product-level version could easily be added as a separate model.
*/

with items as (

    select * from {{ ref('stg_olist__order_items') }}

),

products as (

    select * from {{ ref('stg_olist__products') }}

),

orders as (

    select * from {{ ref('stg_olist__orders') }}
    where order_status not in ('canceled', 'unavailable')

),

reviews as (

    select * from {{ ref('stg_olist__reviews') }}

),

items_enriched as (

    select
        i.order_id,
        i.product_id,
        i.seller_id,
        i.item_price,
        i.freight_value,
        i.item_total,
        p.category_name,
        p.weight_grams,
        o.ordered_at,
        r.review_score

    from items i
    inner join orders o
        on i.order_id = o.order_id
    left join products p
        on i.product_id = p.product_id
    left join reviews r
        on i.order_id = r.order_id

),

category_metrics as (

    select
        coalesce(category_name, 'uncategorized') as category_name,

        -- Volume
        count(*)                             as total_items_sold,
        count(distinct order_id)             as total_orders,
        count(distinct product_id)           as unique_products,
        count(distinct seller_id)            as unique_sellers,

        -- Revenue
        sum(item_price)                      as total_product_revenue,
        sum(freight_value)                   as total_freight_revenue,
        sum(item_total)                      as total_revenue,
        {{ safe_divide('sum(item_price)', 'count(*)') }} as avg_item_price,

        -- Revenue concentration
        {{ safe_divide(
            'sum(item_total)',
            '(select sum(item_total) from items_enriched)'
        ) }} as revenue_share,

        -- Quality
        avg(review_score)                    as avg_review_score,
        count(review_score)                  as review_count,
        {{ safe_divide(
            'sum(case when review_score >= 4 then 1 else 0 end)',
            'count(review_score)'
        ) }} as positive_review_rate,

        -- Physical
        avg(weight_grams)                    as avg_weight_grams,

        -- Time range
        min(ordered_at)                      as first_sale_at,
        max(ordered_at)                      as last_sale_at

    from items_enriched
    group by 1

)

select
    *,

    -- Rank categories by revenue
    row_number() over (order by total_revenue desc) as revenue_rank

from category_metrics
order by total_revenue desc
