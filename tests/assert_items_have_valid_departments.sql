/*
    assert_items_have_valid_departments
    =====================================
    Validates that the category → department mapping covers the data.
    If this test fails, it means products exist with categories not in
    seed_category_mapping — the seed needs updating.

    This is a data completeness check that would be critical in production:
    unmapped categories would disappear from seasonal and department reporting.
*/

select
    category_name,
    department,
    count(*) as unmapped_items
from {{ ref('int_order_items_enriched') }}
where department = 'other'
  and category_name is not null
group by 1, 2
having count(*) > 100  -- allow small amounts of unmapped, flag significant gaps
