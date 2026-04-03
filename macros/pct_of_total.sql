/*
    pct_of_total
    =============
    Calculates a value as a percentage of a column's total.
    Useful for revenue concentration and share-of-X analysis.

    Usage:
        {{ pct_of_total('revenue', 'sum(revenue)') }}

    For use inside a select with a group by, pass a pre-aggregated
    column or wrap in a window function.
*/

{% macro pct_of_total(value_column, total_expression=none) %}
    {% if total_expression %}
        {{ safe_divide(value_column, total_expression) }}
    {% else %}
        {{ safe_divide(
            value_column,
            'sum(' ~ value_column ~ ') over ()'
        ) }}
    {% endif %}
{% endmacro %}
