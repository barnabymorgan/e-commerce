/*
    assert_return_rates_within_bounds
    ===================================
    Validates that department-level return rates are within realistic bounds
    for clothing e-commerce (0-50%). A rate above 50% would indicate either
    a data quality issue or a seriously broken product category.

    In production, this test acts as an early warning system: if a department
    suddenly spikes above historical norms, something has gone wrong upstream
    (bad batch, supplier issue, sizing problem with a new product).
*/

select
    department,
    collection_season,
    return_rate,
    total_units,
    returned_units
from {{ ref('mart_operations__returns') }}
where return_rate > 0.50
  and total_units >= 10  -- ignore tiny sample sizes
