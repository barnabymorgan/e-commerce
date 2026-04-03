with source as (

    select * from {{ source('olist', 'payments') }}

),

renamed as (

    select
        order_id,
        payment_sequential    as payment_sequence,
        payment_type,
        payment_installments  as installment_count,
        cast(payment_value as decimal(10, 2)) as payment_value

    from source

)

select * from renamed
