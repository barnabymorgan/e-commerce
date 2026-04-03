with source as (

    select * from {{ source('olist', 'customers') }}

),

renamed as (

    select
        customer_id,
        -- customer_unique_id is the TRUE identifier for repeat-purchase analysis.
        -- customer_id is session-level (one per order), so it cannot be used for LTV or cohort work.
        customer_unique_id,
        customer_zip_code_prefix as zip_code,
        customer_city           as city,
        customer_state          as state

    from source

)

select * from renamed
