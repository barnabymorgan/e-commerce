/*
    test_positive_value
    ====================
    Generic test: asserts that a numeric column contains only positive values.
    Useful for revenue, price, and count columns where negatives indicate data issues.

    Usage in YAML:
        columns:
          - name: gmv
            tests:
              - positive_value
*/

{% test positive_value(model, column_name) %}

    select
        {{ column_name }} as invalid_value,
        count(*) as occurrences
    from {{ model }}
    where {{ column_name }} < 0
    group by 1

{% endtest %}
