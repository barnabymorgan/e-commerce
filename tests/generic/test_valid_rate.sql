/*
    test_valid_rate
    ================
    Generic test: asserts that a rate/proportion column is between 0 and 1 (inclusive).
    Catches calculation errors in metrics like return_rate, retention_rate, margin_rate.

    Usage in YAML:
        columns:
          - name: return_rate
            tests:
              - valid_rate
*/

{% test valid_rate(model, column_name) %}

    select
        {{ column_name }} as invalid_rate,
        count(*) as occurrences
    from {{ model }}
    where {{ column_name }} is not null
      and ({{ column_name }} < 0 or {{ column_name }} > 1)
    group by 1

{% endtest %}
