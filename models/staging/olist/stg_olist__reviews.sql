with source as (

    select * from {{ source('olist', 'reviews') }}

),

renamed as (

    select
        review_id,
        order_id,
        review_score,
        review_comment_title   as comment_title,
        review_comment_message as comment_body,
        cast(review_creation_date as timestamp)     as reviewed_at,
        cast(review_answer_timestamp as timestamp)   as review_answered_at

    from source

)

select * from renamed
