# AI Co-Pilot Workflow — How I Used AI in This Project

> This document records how I used AI tools (Claude, ChatGPT) during the development
> of this analytics platform. Passenger's job description explicitly values candidates
> who "experiment with AI" — this is that experiment, documented transparently.

---

## 1. Model Documentation Generation

**Problem:** Writing YAML descriptions for 20+ models and 80+ columns is tedious and
error-prone. Descriptions often get skipped entirely in real projects.

**AI approach:** I fed each SQL model into Claude and asked it to generate dbt-compatible
YAML descriptions. I then reviewed and edited every description for accuracy.

**Prompt template used:**

```
Given this dbt SQL model, generate a YAML schema file with:
- A model-level description explaining the grain, purpose, and key design decisions
- Column-level descriptions for every column
- Appropriate dbt tests (unique, not_null, accepted_values, relationships)

Model SQL:
{paste SQL here}
```

**Result:** Documentation coverage went from "I'll do it later" to 100% on day one.
The key insight is that AI-generated descriptions are a *starting point* — I edited
roughly 40% of them to add context that only a human analyst would know (e.g. the
`customer_id` vs `customer_unique_id` distinction).

---

## 2. SQL Review & Optimisation

**Problem:** Complex CTEs with multiple joins can hide subtle bugs (fan-out, null handling).

**AI approach:** After writing `int_orders_enriched`, I asked Claude to review the SQL
for potential issues. It caught two things I'd missed:
- A possible fan-out from the reviews join (1:many if duplicates existed)
- Missing `coalesce()` on aggregated columns from left joins

**Prompt template used:**

```
Review this dbt SQL model for:
1. Join fan-out risks
2. Null handling gaps
3. Performance concerns with DuckDB
4. Naming consistency with dbt conventions

{paste SQL here}
```

---

## 3. Test Case Generation

**Problem:** Deciding which tests to write beyond the obvious `unique` and `not_null`.

**AI approach:** I described the business domain and asked for test suggestions. The
most valuable output was `accepted_values` tests for `order_status` and `payment_type`,
which caught a `not_defined` payment type I hadn't accounted for.

---

## 4. README & Decision Documentation

**AI approach:** I drafted the README structure myself, then used Claude to help
articulate my modelling decisions more clearly. The "Key Modelling Decisions" section
was human-written content, AI-polished for clarity.

---

## What Worked Well

- **Documentation velocity** — AI cut documentation time by ~70%
- **Bug catching** — AI review found real issues in complex joins
- **Consistency** — AI-generated descriptions follow a uniform style

## What Didn't Work

- **Business context** — AI doesn't know *why* you made a modelling choice, only *what* the code does
- **DuckDB-specific syntax** — Occasionally suggested BigQuery/Snowflake syntax that doesn't work in DuckDB
- **Over-testing** — Suggested tests that were technically correct but operationally noisy

## My Takeaway

AI is most valuable as a *reviewer and accelerator*, not a replacement for analytical
thinking. The models, grain decisions, and business logic were all human decisions.
AI helped me ship them faster and with better documentation.
