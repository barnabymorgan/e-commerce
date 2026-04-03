/*
    assert_market_shares_sum_to_one
    =================================
    Validates that market GMV shares sum to approximately 1.0 for each month.
    A significant deviation would indicate a join issue in the market mapping
    (e.g. customers falling through to no market, or being double-counted).

    Tolerance: allows 0.01 deviation to account for rounding.
*/

select
    order_month,
    sum(gmv_share) as total_share,
    abs(1.0 - sum(gmv_share)) as deviation
from {{ ref('mart_finance__market_performance') }}
where gmv_share is not null
group by 1
having abs(1.0 - sum(gmv_share)) > 0.01
