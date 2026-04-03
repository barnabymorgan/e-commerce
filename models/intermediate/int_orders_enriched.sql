/*
    int_orders_enriched
    ====================
    Core intermediate model that joins orders with customer, item, payment, and review data.
    This is the single "wide" table that all downstream marts read from.

    Grain: one row per order.

    Design decision: We aggregate item-level and payment-level data up to the order grain here,
    so that mart models don't need to worry about fan-out from one-to-many joins.
*/

with orders as (

    select * from {{ ref('stg_olist__orders') }}

),

customers as (

    select * from {{ ref('stg_olist__customers') }}

),

order_items_agg as (

    select
        order_id,
        count(*)                    as item_count,
        count(distinct product_id)  as distinct_product_count,
        count(distinct seller_id)   as distinct_seller_count,
        sum(item_price)             as items_subtotal,
        sum(freight_value)          as freight_total,
        sum(item_total)             as order_total

    from {{ ref('stg_olist__order_items') }}
    group by 1

),

payments_agg as (

    select
        order_id,
        count(*)                                                    as payment_count,
        sum(payment_value)                                          as payment_total,
        max(case when payment_type = 'credit_card' then 1 else 0 end) as has_credit_card,
        max(case when payment_type = 'boleto' then 1 else 0 end)     as has_boleto,
        max(case when payment_type = 'voucher' then 1 else 0 end)    as has_voucher,
        max(installment_count)                                       as max_installments

    from {{ ref('stg_olist__payments') }}
    group by 1

),

reviews as (

    select
        order_id,
        review_score,
        reviewed_at

    from {{ ref('stg_olist__reviews') }}

),

final as (

    select
        -- Order identifiers
        o.order_id,
        o.order_status,

        -- Customer
        c.customer_unique_id,
        c.city              as customer_city,
        c.state             as customer_state,

        -- Timestamps
        o.ordered_at,
        o.approved_at,
        o.shipped_at,
        o.delivered_at,
        o.estimated_delivery_at,

        -- Delivery metrics
        date_diff('day', o.ordered_at, o.delivered_at)            as days_to_deliver,
        date_diff('day', o.ordered_at, o.shipped_at)              as days_to_ship,
        date_diff('day', o.delivered_at, o.estimated_delivery_at) as delivery_vs_estimate_days,
        case
            when o.delivered_at <= o.estimated_delivery_at then true
            else false
        end as is_delivered_on_time,

        -- Items
        coalesce(oi.item_count, 0)              as item_count,
        coalesce(oi.distinct_product_count, 0)  as distinct_product_count,
        coalesce(oi.distinct_seller_count, 0)   as distinct_seller_count,
        coalesce(oi.items_subtotal, 0)          as items_subtotal,
        coalesce(oi.freight_total, 0)           as freight_total,
        coalesce(oi.order_total, 0)             as order_total,

        -- Payments
        coalesce(p.payment_count, 0)    as payment_count,
        coalesce(p.payment_total, 0)    as payment_total,
        coalesce(p.has_credit_card, 0)  as has_credit_card,
        coalesce(p.has_boleto, 0)       as has_boleto,
        coalesce(p.has_voucher, 0)      as has_voucher,
        coalesce(p.max_installments, 0) as max_installments,

        -- Reviews
        r.review_score,
        r.reviewed_at,
        case
            when r.review_score >= 4 then 'positive'
            when r.review_score = 3  then 'neutral'
            when r.review_score <= 2 then 'negative'
        end as review_sentiment

    from orders o
    left join customers c
        on o.customer_id = c.customer_id
    left join order_items_agg oi
        on o.order_id = oi.order_id
    left join payments_agg p
        on o.order_id = p.order_id
    left join reviews r
        on o.order_id = r.order_id

)

select * from final
