# CI/CD Pipeline — Why It Matters and How It Works

## Why CI/CD for a dbt Project?

In a traditional software engineering team, CI/CD (Continuous Integration / Continuous Deployment)
is standard practice. But in analytics, it's still rare — and that's exactly why having it in a
portfolio project stands out. Here's why it matters specifically for a data team:

### The Problem Without CI/CD

Without automated checks, every change to a dbt project carries risk:

- **Broken references**: You rename a model but forget to update a downstream `ref()`.
  Nothing catches it until someone runs `dbt run` manually and it fails — possibly in production.
- **Silent schema changes**: You add a column to a staging model, but a mart that depends
  on `select *` from an intermediate picks up unexpected nulls. No one notices until a
  dashboard shows wrong numbers next Monday.
- **Test regressions**: You modify a CTE and accidentally break a uniqueness constraint.
  Without CI, this only surfaces when someone happens to run `dbt test`.
- **Style drift**: One analyst writes `SELECT`, another writes `select`. Over time, the
  codebase becomes inconsistent and harder to review.

### What CI/CD Solves

Automated pipelines catch these problems **before they reach production**:

1. **Every pull request gets validated** — if your SQL doesn't compile, the PR can't merge.
2. **Tests run automatically** — relationship tests, uniqueness checks, and custom validations
   all execute on every change.
3. **Style is enforced consistently** — SQLFluff catches formatting issues without manual review.
4. **Documentation stays current** — the docs site is regenerated on every merge to main.

For a lean data team like Passenger's (where the JD mentions "punching above our weight"),
CI/CD is a force multiplier: it lets a small team move fast without breaking things.

---

## Pipeline Architecture

```
PR opened / updated
        │
        ▼
┌───────────────┐
│   SQL Lint    │  ← SQLFluff checks style (non-blocking for now)
└───────┬───────┘
        │
        ▼
┌───────────────┐
│  Build & Test │  ← dbt compile + parse (catches ref errors, YAML issues)
└───────┬───────┘
        │
        │  (only on merge to main)
        ▼
┌───────────────┐     ┌──────────────────┐
│  Integration  │     │    Ingestion      │
│    Test       │     │    Validation     │
│               │     │                   │
│  dbt run +    │     │  run_ingestion.py │
│  dbt test     │     │  --validate-only  │
│  with data    │     │                   │
└───────┬───────┘     └──────────────────┘
        │
        ▼
  Upload dbt docs
  as build artifact
```

### Job Breakdown

| Job | Trigger | What It Does | Why |
|-----|---------|-------------|-----|
| **SQL Lint** | Every PR | Runs SQLFluff on all models | Catches style issues early, keeps codebase consistent |
| **Build & Test** | Every PR | `dbt compile` + `dbt parse` | Validates all refs, sources, and YAML without needing data |
| **Integration Test** | Merge to main | Full `dbt run` + `dbt test` with real data | Confirms everything works end-to-end |
| **Ingestion Validation** | Merge to main | Runs the data_ingestion validator | Catches upstream data quality issues |

---

## Test Layers

The project has three layers of testing, each catching different failure modes:

### 1. Schema Tests (in YAML)
Defined in `_models.yml` files alongside model documentation.

- `unique` / `not_null` — basic data integrity
- `accepted_values` — enum validation (order_status, payment_type, customer_segment)
- `relationships` — referential integrity (FK checks between models)

These are the **first line of defence**. They run on every `dbt test` and catch the
most common data issues.

### 2. Custom Generic Tests (reusable)
In `tests/generic/`:

- `positive_value` — asserts numeric columns are non-negative (revenue, counts)
- `valid_rate` — asserts rate columns are between 0 and 1 (return_rate, retention_rate)

These are **reusable across any model** — add them to any column in YAML.

### 3. Singular Tests (business-specific)
In `tests/`:

- `assert_no_negative_order_totals` — catches aggregation bugs in the intermediate layer
- `assert_items_have_valid_departments` — catches gaps in the category mapping seed
- `assert_return_rates_within_bounds` — early warning if a department's returns spike
- `assert_market_shares_sum_to_one` — catches join issues in the market mapping

These are **business logic checks** — they encode domain knowledge about what the data
*should* look like. They're the kind of tests a Head of BI would care about.

---

## Local Development Workflow

The Makefile provides shortcuts for the most common tasks:

```bash
make ci          # Simulate the full CI pipeline locally before pushing
make lint        # Check SQL style
make run         # Build all models
make test        # Run all tests
make run-trading # Build only trading domain models
make fresh       # Full clean rebuild from scratch
```

The recommended workflow before pushing a PR:

```bash
# 1. Make your changes
# 2. Run the local CI simulation
make ci

# 3. If it passes, push and open a PR
git push origin feature/my-change
```

---

## What This Demonstrates to Passenger

The JD says they want someone who can "write production-quality SQL" and "maintain
documentation." CI/CD is how you *enforce* those standards at scale:

- **Production quality** isn't just about writing clean code — it's about having automated
  systems that prevent bad code from reaching production.
- **Documentation** doesn't just mean writing READMEs — it means building a system where
  docs are generated automatically and stay in sync with the code.
- **Innovation** — most analytics teams don't have CI/CD. Having it in your portfolio
  signals that you think about data engineering with software engineering rigour.
