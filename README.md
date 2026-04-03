# E-Commerce Analytics Platform

An end-to-end analytics stack built with **dbt + DuckDB**, modelling a DTC outdoor/e-commerce brand across customer, product, marketing, and finance domains.

Built using the [Brazilian E-Commerce (Olist)](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) dataset — ~100k real orders with customers, products, payments, reviews, and sellers.

---

## Stack

| Layer           | Tool                        |
|-----------------|-----------------------------|
| Warehouse       | DuckDB (local, zero-config) |
| Transformation  | dbt Core (dbt-duckdb)       |
| BI / Dashboards | Looker Studio or Lightdash  |
| Source data     | Olist dataset (Kaggle)      |

---

## Project Structure

```
ecommerce_analytics/
├── models/
│   ├── staging/olist/           # 7 staging models + source & model YAML
│   │   ├── _olist__sources.yml
│   │   ├── _olist__models.yml
│   │   ├── stg_olist__orders.sql
│   │   ├── stg_olist__customers.sql
│   │   ├── stg_olist__order_items.sql
│   │   ├── stg_olist__products.sql
│   │   ├── stg_olist__payments.sql
│   │   ├── stg_olist__reviews.sql
│   │   └── stg_olist__sellers.sql
│   ├── intermediate/            # Core enriched fact tables
│   │   ├── _int__models.yml
│   │   ├── int_orders_enriched.sql
│   │   └── int_order_items_enriched.sql  # Item-grain with clothing dimensions
│   └── marts/                   # Business-domain tables
│       ├── _marts__models.yml
│       ├── finance/
│       │   ├── mart_finance__daily_revenue.sql
│       │   └── mart_finance__market_performance.sql  # International markets
│       ├── customer/
│       │   └── mart_customer__ltv.sql
│       ├── product/
│       │   └── mart_product__performance.sql
│       ├── marketing/
│       │   └── mart_marketing__cohorts.sql
│       ├── trading/                                   # Clothing-specific
│       │   └── mart_trading__seasonal_performance.sql
│       └── operations/                                # Clothing-specific
│           └── mart_operations__returns.sql
├── seeds/
│   ├── _seeds__models.yml
│   ├── seed_category_mapping.csv    # Olist → clothing departments/seasons
│   └── seed_market_mapping.csv      # States → international markets
├── tests/
│   ├── generic/                     # Reusable custom tests
│   │   ├── test_positive_value.sql
│   │   └── test_valid_rate.sql
│   ├── assert_no_negative_order_totals.sql
│   ├── assert_items_have_valid_departments.sql
│   ├── assert_return_rates_within_bounds.sql
│   └── assert_market_shares_sum_to_one.sql
├── macros/
│   ├── safe_divide.sql          # Division-by-zero protection
│   └── pct_of_total.sql         # Percentage-of-total helper
├── data_ingestion/              # Ingestion pipeline (load + validate)
│   ├── __init__.py
│   ├── source_config.py         # Source definitions, schemas, validation rules
│   ├── loader.py                # CSV → DuckDB with schema enforcement
│   └── validator.py             # Post-load data quality checks
├── .github/workflows/
│   └── dbt_ci.yml               # CI/CD pipeline (lint → build → test → docs)
├── analyses/
│   ├── ai_prompts.md            # Documented AI co-pilot workflow
│   └── ci_cd_documentation.md   # CI/CD rationale and architecture
├── run_ingestion.py             # Full ingestion runner (load + validate)
├── setup.py                     # Quick-start wrapper (download + ingest)
├── Makefile                     # Local dev shortcuts (make ci, make lint, etc)
├── .sqlfluff                    # SQL linter configuration
├── dbt_project.yml
├── profiles.yml
├── packages.yml
└── README.md
```

---

## Data Lineage

```
Ingestion              Sources (raw)          Staging              Intermediate             Marts
═════════              ═════════════          ═══════              ════════════             ═════

                       orders ──────────→ stg_olist__orders ──────┐
                       customers ───────→ stg_olist__customers ───┤
CSVs ──→ loader.py ──→ order_items ─────→ stg_olist__order_items ─┤                      ┌→ mart_finance__daily_revenue
  │      (schema       products ────────→ stg_olist__products ────┤── int_orders ────────┤→ mart_customer__ltv
  │       enforce)     payments ────────→ stg_olist__payments ────┤   _enriched          ├→ mart_product__performance
  │                    reviews ─────────→ stg_olist__reviews ─────┤                      └→ mart_marketing__cohorts
  │                    sellers ─────────→ stg_olist__sellers ─────┘
  │                                                               │
  │                    Seeds                                      │                      ┌→ mart_trading__seasonal_performance
  │                    ─────                                      ├── int_order_items ───┤→ mart_operations__returns
  │                    seed_category_mapping ──────────────────────┤   _enriched          └→ mart_finance__market_performance
  │                    seed_market_mapping ────────────────────────┘
  │
  └──→ validator.py (row counts, nulls, PKs, FK integrity)
```

---

## Data Ingestion

The `data_ingestion/` module handles everything between raw CSVs and dbt. It's a proper Python package — not just a setup script — designed to show production-quality thinking around data loading.

### Architecture

The pipeline has three components, each with a single responsibility:

**`source_config.py`** is the central registry. Every source table is defined here with its CSV filename, target DuckDB table, expected column types, primary keys, not-null constraints, and an expected row-count range. If the upstream dataset changes, you edit this one file — nothing else needs to change.

**`loader.py`** reads CSVs into DuckDB with explicit schema enforcement. Rather than relying on DuckDB's auto-detection (which can mistype columns silently), it builds a `TRY_CAST` select for every column using the types defined in `source_config.py`. Each load returns a structured result dict so downstream processes know exactly what happened.

**`validator.py`** runs post-load data quality checks across four dimensions:
- **Row count sanity** — is the loaded table within the expected range? Catches truncated files or unexpected bloat.
- **Not-null enforcement** — are critical columns fully populated? Catches upstream data quality regressions.
- **Primary key uniqueness** — are declared keys actually unique? Catches deduplication issues before they fan out in dbt joins.
- **Referential integrity** — do foreign keys point to valid parents? Catches orphaned rows (e.g. order_items referencing a non-existent order) at ingestion time, before dbt relationship tests.

### Usage

```bash
# Full pipeline: load + validate
python run_ingestion.py

# Validate existing tables without reloading
python run_ingestion.py --validate-only

# Load without validation (fast iteration)
python run_ingestion.py --skip-validate

# Quick start (download from Kaggle + ingest + validate)
python setup.py
```

### Why This Matters

This separation mirrors how production data pipelines work. In a real stack, ingestion (Fivetran, Airbyte, custom scripts) and transformation (dbt) are distinct layers with distinct failure modes. By validating at ingestion time, you catch bad data before it propagates through 20+ dbt models — saving debugging time and preventing dashboards from showing garbage numbers.

---

## Quick Start

### Prerequisites

- Python 3.9+
- pip
- Kaggle API credentials ([setup guide](https://www.kaggle.com/docs/api#authentication))

### Setup

```bash
# 1. Clone the repo
git clone <your-repo-url>
cd ecommerce_analytics

# 2. Install dependencies
pip install dbt-duckdb duckdb kaggle

# 3. Set up Kaggle credentials (one-time)
#    Download your token from https://www.kaggle.com/settings → "Create New Token"
#    Move it to ~/.kaggle/kaggle.json
chmod 600 ~/.kaggle/kaggle.json

# 4. Pull data from Kaggle + load into DuckDB (fully automated)
python setup.py

# 5. Run dbt
dbt deps          # install packages
dbt debug         # verify DuckDB connection
dbt run           # build all models
dbt test          # run all tests

# 6. (Optional) Browse the docs
dbt docs generate
dbt docs serve
```

---

## Key Modelling Decisions

### 1. `customer_unique_id` vs `customer_id`

The Olist dataset assigns a **new `customer_id` for every order**. This means a repeat customer gets a different `customer_id` each time they purchase. The `customer_unique_id` field is the true cross-order identifier.

This is a critical distinction: if you use `customer_id` for LTV or cohort analysis, every customer looks like a one-time buyer. All downstream models use `customer_unique_id`.

### 2. Pre-aggregation in `int_orders_enriched`

Items and payments have a one-to-many relationship with orders. If you join them directly in a mart, you get row fan-out (one order row becomes N rows). Instead, I aggregate items and payments to the order grain in the intermediate layer, so every mart reads from a clean one-row-per-order table.

### 3. Ephemeral intermediate, materialised marts

Staging models are **views** (lightweight, always fresh). The intermediate model is **ephemeral** (inlined into downstream queries — no wasted storage). Marts are **tables** (materialised for dashboard performance). This is a deliberate trade-off between compute cost and query speed.

### 4. Product performance at category grain

The dataset has ~33,000 unique products but only ~74 categories. For dashboard consumption, category is the more useful analytical dimension. A product-level mart could be added separately if needed.

### 5. Cohort analysis with retention curves

The marketing mart outputs one row per `(cohort × months_since_acquisition)`, not one row per cohort. This shape is designed to plug directly into a retention heatmap in Looker Studio or Lightdash without additional transformation.

---

## Marts Overview

| Mart | Grain | Key Metrics | Domain |
|------|-------|-------------|--------|
| `mart_finance__daily_revenue` | Day | GMV, AOV, rolling 30-day averages, cumulative revenue | Finance |
| `mart_finance__market_performance` | Market × Month | GMV by market, international share, MoM/YoY growth | Finance |
| `mart_customer__ltv` | Customer | Lifetime revenue, order count, segment, revenue tier, cohort | Customer |
| `mart_product__performance` | Category | Revenue, volume, review scores, revenue concentration | Product |
| `mart_marketing__cohorts` | Cohort × Month | Retention rate, repeat purchase rate, cohort LTV | Marketing |
| `mart_trading__seasonal_performance` | Collection × Dept | Season-over-season growth, margin, revenue share | Trading |
| `mart_operations__returns` | Dept × Season | Return rate, margin impact, delivery-driven returns | Operations |

---

## Clothing E-Commerce Models

Three models are specifically designed around how outdoor DTC brands like Passenger operate:

### Seasonal Trading (`mart_trading__seasonal_performance`)

Clothing brands think in **collections** (SS25, AW25), not calendar months. This model tags every order with a collection code and calculates season-over-season growth by department. A buyer would use this to answer: "How did activewear perform in SS18 vs SS17? Should we increase our buy for SS19?"

The `seed_category_mapping` translates generic Olist categories into clothing-relevant departments (menswear, womenswear, activewear, footwear, accessories, outdoor_gear). In production at Passenger, this mapping would come from Shopify product metafields or a PIM system.

### Returns Analysis (`mart_operations__returns`)

Clothing e-commerce has return rates of 20-40% — far higher than other categories. Every return destroys margin: the item needs inspecting, repackaging, restocking, and often gets marked down. This model surfaces return rates by department, tests the hypothesis that late delivery drives returns (by comparing `return_rate_late_delivery` vs `return_rate_on_time_delivery`), and estimates recoverable revenue if underperforming departments matched the best-performing ones.

The Olist dataset lacks explicit return data, so we use order cancellations as a proxy. The model documents this limitation and notes that production would use Shopify refund data.

### International Markets (`mart_finance__market_performance`)

Passenger grew international sales from 1% to 40% of revenue in two years. This model tracks that trajectory: GMV, AOV, and customer acquisition by market region, with month-over-month and year-over-year growth rates. The `international_revenue_share` metric is a single number that tells the story of global expansion.

Customer states are mapped to market regions via `seed_market_mapping`, simulating Passenger's Shopify Markets configuration.

---

## Testing Strategy

Three layers of testing, each catching different failure modes:

**Schema tests (YAML)** — the first line of defence, defined alongside model documentation. Includes `unique`, `not_null`, `relationships` (FK integrity), and `accepted_values` (enums like `order_status`, `customer_segment`).

**Custom generic tests (reusable)** — in `tests/generic/`. `positive_value` asserts numeric columns are non-negative; `valid_rate` asserts rate columns are between 0 and 1. Add them to any column in YAML.

**Singular tests (business logic)** — in `tests/`. These encode domain knowledge:
- `assert_no_negative_order_totals` — catches aggregation bugs in the intermediate layer
- `assert_items_have_valid_departments` — catches gaps in the category mapping seed
- `assert_return_rates_within_bounds` — early warning if a department's returns spike above 50%
- `assert_market_shares_sum_to_one` — catches join issues in the market mapping

Run `dbt test` to execute all tests, or `dbt test --select tag:clothing` to test only clothing-specific models.

---

## CI/CD Pipeline

The project includes a full GitHub Actions CI/CD pipeline (`.github/workflows/dbt_ci.yml`) with four jobs:

| Job | Trigger | What It Does |
|-----|---------|-------------|
| **SQL Lint** | Every PR | SQLFluff checks code style and consistency |
| **Build & Test** | Every PR | `dbt compile` + `dbt parse` — catches broken refs and YAML errors without data |
| **Integration Test** | Merge to main | Full `dbt run` + `dbt test` with real Olist data |
| **Ingestion Validation** | Merge to main | Runs `run_ingestion.py --validate-only` against loaded data |

### Why CI/CD Matters for Analytics

Most analytics teams don't have CI/CD — and that's a problem. Without it, every change to a dbt model carries silent risk: broken references, schema drift, test regressions, and style inconsistency. These only surface when someone manually runs `dbt test`, which might be days after the bad change was merged.

CI/CD catches these problems **before they reach production**. For a lean data team like Passenger's — where the JD mentions wanting to "punch above our weight" — it's a force multiplier: a small team can move fast without breaking dashboards.

The full CI/CD rationale is documented in [`analyses/ci_cd_documentation.md`](analyses/ci_cd_documentation.md).

### Local Development

A `Makefile` provides shortcuts for common tasks:

```bash
make ci           # Simulate the full CI pipeline locally before pushing
make lint         # Check SQL style with SQLFluff
make run-trading  # Build only trading domain models
make fresh        # Full clean rebuild from scratch
```

---

## AI Co-Pilot Usage

I used AI (Claude) as a development accelerator for documentation, SQL review, and test generation. The full methodology and prompt templates are documented in [`analyses/ai_prompts.md`](analyses/ai_prompts.md).

Key takeaway: AI cut documentation time by ~70% and caught real bugs in complex joins, but all modelling decisions, grain choices, and business logic were human-driven.

---

## Dashboard Recommendations

Six focused views designed to answer real business questions:

1. **Trading Overview** — GMV, AOV, order volume trends (source: `mart_finance__daily_revenue`)
2. **Customer Health** — New vs returning, LTV cohorts, churn signals (source: `mart_customer__ltv`)
3. **Product Performance** — Top categories, revenue concentration (source: `mart_product__performance`)
4. **Cohort Retention** — Retention heatmap, repeat purchase rates (source: `mart_marketing__cohorts`)
5. **Seasonal Trading** — Collection-over-collection performance, department growth, margin analysis (source: `mart_trading__seasonal_performance`)
6. **International Markets** — Market-level GMV, international revenue share trajectory, delivery quality by region (source: `mart_finance__market_performance`)

---

## License

This project uses the publicly available [Olist dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) under Kaggle's terms.
