/*
    safe_divide
    ============
    Prevents division-by-zero errors by returning null when the denominator is 0.
    Used extensively in mart models for rate and average calculations.

    Usage:
        {{ safe_divide('sum(revenue)', 'count(*)') }}
        → case when count(*) = 0 then null else sum(revenue) / count(*) end
*/

{% macro safe_divide(numerator, denominator, decimal_places=4) %}
    case
        when {{ denominator }} = 0 or {{ denominator }} is null
            then null
        else round(
            cast({{ numerator }} as double) / cast({{ denominator }} as double),
            {{ decimal_places }}
        )
    end
{% endmacro %}
