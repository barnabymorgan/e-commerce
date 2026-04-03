with source as (

    select * from {{ source('olist', 'products') }}

),

renamed as (

    select
        product_id,
        product_category_name                     as category_name,
        product_name_lenght                        as name_length,
        product_description_lenght                 as description_length,
        product_photos_qty                         as photo_count,
        cast(product_weight_g as decimal(10, 2))   as weight_grams,
        cast(product_length_cm as decimal(10, 2))  as length_cm,
        cast(product_height_cm as decimal(10, 2))  as height_cm,
        cast(product_width_cm as decimal(10, 2))   as width_cm

    from source

)

select * from renamed
