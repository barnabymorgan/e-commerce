/*
    assert_no_negative_order_totals
    =================================
    Singular test: validates that no order in the enriched intermediate table
    has a negative total. A negative order total would indicate either a data
    loading issue or an aggregation bug in the intermediate model.
*/

select
    order_id,
    order_total,
    items_subtotal,
    freight_total
from {{ ref('int_orders_enriched') }}
where order_total < 0
   or items_subtotal < 0
   or freight_total < 0
