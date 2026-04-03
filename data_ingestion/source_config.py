"""
source_config.py — Source definitions and validation rules
===========================================================

Central registry of every raw source table:
  - CSV filename → DuckDB table mapping
  - Expected columns and types (for schema enforcement)
  - Validation rules (not-null columns, expected row ranges, unique keys)

If the Olist dataset is updated or you swap in a different source,
edit this file — nothing else needs to change.
"""

SCHEMA = "raw"
RAW_DATA_DIR = "raw_data"
DB_PATH = "ecommerce.duckdb"

# ── Source Definitions ──────────────────────────────
# Each source defines:
#   csv_file:        filename expected in raw_data/
#   table:           target table name in DuckDB (under the raw schema)
#   required:        True = pipeline fails if missing, False = skipped with warning
#   columns:         dict of column_name → DuckDB type (used for schema enforcement)
#   primary_key:     column(s) that should be unique (validated post-load)
#   not_null:        columns that must never contain nulls
#   expected_rows:   (min, max) range — sanity check that the file isn't truncated or bloated

SOURCES = [
    {
        "csv_file": "olist_orders_dataset.csv",
        "table": "orders",
        "required": True,
        "columns": {
            "order_id":                       "VARCHAR",
            "customer_id":                    "VARCHAR",
            "order_status":                   "VARCHAR",
            "order_purchase_timestamp":       "VARCHAR",
            "order_approved_at":              "VARCHAR",
            "order_delivered_carrier_date":   "VARCHAR",
            "order_delivered_customer_date":  "VARCHAR",
            "order_estimated_delivery_date":  "VARCHAR",
        },
        "primary_key": ["order_id"],
        "not_null": ["order_id", "customer_id", "order_status", "order_purchase_timestamp"],
        "expected_rows": (90_000, 110_000),
    },
    {
        "csv_file": "olist_order_items_dataset.csv",
        "table": "order_items",
        "required": True,
        "columns": {
            "order_id":            "VARCHAR",
            "order_item_id":       "INTEGER",
            "product_id":          "VARCHAR",
            "seller_id":           "VARCHAR",
            "shipping_limit_date": "VARCHAR",
            "price":               "DOUBLE",
            "freight_value":       "DOUBLE",
        },
        "primary_key": ["order_id", "order_item_id"],
        "not_null": ["order_id", "order_item_id", "product_id", "price"],
        "expected_rows": (100_000, 120_000),
    },
    {
        "csv_file": "olist_customers_dataset.csv",
        "table": "customers",
        "required": True,
        "columns": {
            "customer_id":              "VARCHAR",
            "customer_unique_id":       "VARCHAR",
            "customer_zip_code_prefix": "VARCHAR",
            "customer_city":            "VARCHAR",
            "customer_state":           "VARCHAR",
        },
        "primary_key": ["customer_id"],
        "not_null": ["customer_id", "customer_unique_id"],
        "expected_rows": (90_000, 110_000),
    },
    {
        "csv_file": "olist_products_dataset.csv",
        "table": "products",
        "required": True,
        "columns": {
            "product_id":                 "VARCHAR",
            "product_category_name":      "VARCHAR",
            "product_name_lenght":        "INTEGER",
            "product_description_lenght": "INTEGER",
            "product_photos_qty":         "INTEGER",
            "product_weight_g":           "DOUBLE",
            "product_length_cm":          "DOUBLE",
            "product_height_cm":          "DOUBLE",
            "product_width_cm":           "DOUBLE",
        },
        "primary_key": ["product_id"],
        "not_null": ["product_id"],
        "expected_rows": (30_000, 35_000),
    },
    {
        "csv_file": "olist_order_payments_dataset.csv",
        "table": "payments",
        "required": True,
        "columns": {
            "order_id":             "VARCHAR",
            "payment_sequential":   "INTEGER",
            "payment_type":         "VARCHAR",
            "payment_installments": "INTEGER",
            "payment_value":        "DOUBLE",
        },
        "primary_key": ["order_id", "payment_sequential"],
        "not_null": ["order_id", "payment_type", "payment_value"],
        "expected_rows": (100_000, 110_000),
    },
    {
        "csv_file": "olist_order_reviews_dataset.csv",
        "table": "reviews",
        "required": True,
        "columns": {
            "review_id":               "VARCHAR",
            "order_id":                "VARCHAR",
            "review_score":            "INTEGER",
            "review_comment_title":    "VARCHAR",
            "review_comment_message":  "VARCHAR",
            "review_creation_date":    "VARCHAR",
            "review_answer_timestamp": "VARCHAR",
        },
        "primary_key": ["review_id"],
        "not_null": ["review_id", "order_id", "review_score"],
        "expected_rows": (95_000, 105_000),
    },
    {
        "csv_file": "olist_sellers_dataset.csv",
        "table": "sellers",
        "required": True,
        "columns": {
            "seller_id":              "VARCHAR",
            "seller_zip_code_prefix": "VARCHAR",
            "seller_city":            "VARCHAR",
            "seller_state":           "VARCHAR",
        },
        "primary_key": ["seller_id"],
        "not_null": ["seller_id"],
        "expected_rows": (3_000, 4_000),
    },
    {
        "csv_file": "olist_geolocation_dataset.csv",
        "table": "geolocation",
        "required": False,
        "columns": {
            "geolocation_zip_code_prefix": "VARCHAR",
            "geolocation_lat":             "DOUBLE",
            "geolocation_lng":             "DOUBLE",
            "geolocation_city":            "VARCHAR",
            "geolocation_state":           "VARCHAR",
        },
        "primary_key": [],
        "not_null": ["geolocation_zip_code_prefix"],
        "expected_rows": (900_000, 1_100_000),
    },
    {
        "csv_file": "product_category_name_translation.csv",
        "table": "category_translation",
        "required": False,
        "columns": {
            "product_category_name":         "VARCHAR",
            "product_category_name_english": "VARCHAR",
        },
        "primary_key": ["product_category_name"],
        "not_null": ["product_category_name", "product_category_name_english"],
        "expected_rows": (70, 75),
    },
]
