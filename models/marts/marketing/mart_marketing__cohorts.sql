/*
    mart_marketing__cohorts
    ========================
    Monthly acquisition cohort analysis for marketing dashboards.

    Grain: one row per (acquisition_cohort_month × months_since_acquisition).

    Shows how each monthly cohort of new customers behaves over time —
    the foundation for retention curves, repeat purchase rates,
    and cohort-based LTV estimation.
*/

with orders as (

    select * from {{ ref('int_orders_enriched') }}
    where order_status not in ('canceled', 'unavailable')

),

-- Find each customer's first order month
customer_first_order as (

    select
        customer_unique_id,
        date_trunc('month', min(ordered_at)) as acquisition_cohort

    from orders
    group by 1

),

-- Tag every order with the customer's cohort
orders_with_cohort as (

    select
        o.*,
        cfo.acquisition_cohort,
        date_diff(
            'month',
            cfo.acquisition_cohort,
            date_trunc('month', o.ordered_at)
        ) as months_since_acquisition

    from orders o
    inner join customer_first_order cfo
        on o.customer_unique_id = cfo.customer_unique_id

),

-- Cohort summary
cohort_summary as (

    select
        acquisition_cohort,

        -- Cohort size (customers acquired that month)
        count(distinct case when months_since_acquisition = 0
            then customer_unique_id end) as cohort_size,

        -- Total customers who ever returned
        count(distinct case when months_since_acquisition > 0
            then customer_unique_id end) as returning_customers,

        -- Repeat purchase rate
        {{ safe_divide(
            'count(distinct case when months_since_acquisition > 0 then customer_unique_id end)',
            'count(distinct case when months_since_acquisition = 0 then customer_unique_id end)'
        ) }} as repeat_purchase_rate,

        -- Revenue metrics
        sum(order_total)            as cohort_total_revenue,
        sum(case when months_since_acquisition = 0
            then order_total else 0 end) as first_month_revenue,

        -- Avg cohort LTV
        {{ safe_divide(
            'sum(order_total)',
            'count(distinct customer_unique_id)'
        ) }} as avg_customer_ltv,

        -- Quality
        avg(review_score)           as avg_review_score

    from orders_with_cohort
    group by 1

),

-- Retention curve: cohort × period
retention_curve as (

    select
        acquisition_cohort,
        months_since_acquisition,
        count(distinct customer_unique_id) as active_customers,
        count(*)                           as orders_in_period,
        sum(order_total)                   as revenue_in_period

    from orders_with_cohort
    group by 1, 2

)

-- Final output: join summary with retention curve
select
    rc.acquisition_cohort,
    rc.months_since_acquisition,
    rc.active_customers,
    rc.orders_in_period,
    rc.revenue_in_period,

    -- Pull in cohort-level summary
    cs.cohort_size,
    cs.repeat_purchase_rate,
    cs.cohort_total_revenue,
    cs.avg_customer_ltv,
    cs.avg_review_score,

    -- Retention rate for this period
    {{ safe_divide('rc.active_customers', 'cs.cohort_size') }} as retention_rate

from retention_curve rc
left join cohort_summary cs
    on rc.acquisition_cohort = cs.acquisition_cohort
order by rc.acquisition_cohort, rc.months_since_acquisition
