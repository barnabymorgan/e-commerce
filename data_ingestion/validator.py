"""
validator.py — Post-load data quality validation
==================================================

Runs validation checks against loaded tables:
  1. Row count sanity check (within expected range)
  2. Not-null enforcement on critical columns
  3. Primary key uniqueness
  4. Referential integrity between tables

Returns structured results so the runner can decide
whether to abort or proceed with warnings.
"""

import duckdb
import logging

from data_ingestion.source_config import SOURCES, SCHEMA

logger = logging.getLogger(__name__)


class ValidationResult:
    """Single validation check result."""

    def __init__(self, table: str, check: str, passed: bool, detail: str):
        self.table = table
        self.check = check
        self.passed = passed
        self.detail = detail

    def __repr__(self):
        icon = "✓" if self.passed else "✗"
        return f"  {icon}  [{self.table}] {self.check}: {self.detail}"


def validate_row_count(con, source: dict) -> ValidationResult:
    """Check that row count falls within expected range."""
    table = f'{SCHEMA}.{source["table"]}'
    min_rows, max_rows = source["expected_rows"]

    try:
        row_count = con.execute(f"SELECT count(*) FROM {table}").fetchone()[0]
    except Exception:
        return ValidationResult(table, "row_count", False, "Table does not exist")

    passed = min_rows <= row_count <= max_rows
    detail = f"{row_count:,} rows (expected {min_rows:,}–{max_rows:,})"
    return ValidationResult(table, "row_count", passed, detail)


def validate_not_null(con, source: dict) -> list[ValidationResult]:
    """Check that required columns contain no nulls."""
    table = f'{SCHEMA}.{source["table"]}'
    results = []

    for col in source.get("not_null", []):
        try:
            null_count = con.execute(
                f'SELECT count(*) FROM {table} WHERE "{col}" IS NULL'
            ).fetchone()[0]
        except Exception as e:
            results.append(ValidationResult(table, f"not_null({col})", False, str(e)))
            continue

        passed = null_count == 0
        detail = f"{null_count:,} nulls found" if not passed else "No nulls"
        results.append(ValidationResult(table, f"not_null({col})", passed, detail))

    return results


def validate_primary_key(con, source: dict) -> ValidationResult | None:
    """Check that the declared primary key is unique."""
    pk_columns = source.get("primary_key", [])
    if not pk_columns:
        return None

    table = f'{SCHEMA}.{source["table"]}'
    pk_expr = ", ".join(f'"{c}"' for c in pk_columns)

    try:
        dupe_count = con.execute(f"""
            SELECT count(*) FROM (
                SELECT {pk_expr}, count(*) as n
                FROM {table}
                GROUP BY {pk_expr}
                HAVING count(*) > 1
            )
        """).fetchone()[0]
    except Exception as e:
        return ValidationResult(table, f"unique({pk_expr})", False, str(e))

    passed = dupe_count == 0
    detail = f"{dupe_count:,} duplicate keys" if not passed else "All keys unique"
    return ValidationResult(table, f"unique({pk_expr})", passed, detail)


def validate_referential_integrity(con) -> list[ValidationResult]:
    """
    Check foreign key relationships between tables.
    These mirror the dbt relationship tests but run at ingestion time
    so you catch bad data before dbt ever runs.
    """
    fk_checks = [
        {
            "child_table": f"{SCHEMA}.orders",
            "child_col": "customer_id",
            "parent_table": f"{SCHEMA}.customers",
            "parent_col": "customer_id",
        },
        {
            "child_table": f"{SCHEMA}.order_items",
            "child_col": "order_id",
            "parent_table": f"{SCHEMA}.orders",
            "parent_col": "order_id",
        },
        {
            "child_table": f"{SCHEMA}.order_items",
            "child_col": "product_id",
            "parent_table": f"{SCHEMA}.products",
            "parent_col": "product_id",
        },
        {
            "child_table": f"{SCHEMA}.order_items",
            "child_col": "seller_id",
            "parent_table": f"{SCHEMA}.sellers",
            "parent_col": "seller_id",
        },
        {
            "child_table": f"{SCHEMA}.payments",
            "child_col": "order_id",
            "parent_table": f"{SCHEMA}.orders",
            "parent_col": "order_id",
        },
        {
            "child_table": f"{SCHEMA}.reviews",
            "child_col": "order_id",
            "parent_table": f"{SCHEMA}.orders",
            "parent_col": "order_id",
        },
    ]

    results = []
    for fk in fk_checks:
        label = f"fk({fk['child_table'].split('.')[-1]}.{fk['child_col']} → {fk['parent_table'].split('.')[-1]}.{fk['parent_col']})"
        try:
            orphan_count = con.execute(f"""
                SELECT count(*)
                FROM {fk['child_table']} c
                LEFT JOIN {fk['parent_table']} p
                    ON c."{fk['child_col']}" = p."{fk['parent_col']}"
                WHERE p."{fk['parent_col']}" IS NULL
                  AND c."{fk['child_col']}" IS NOT NULL
            """).fetchone()[0]
        except Exception as e:
            results.append(ValidationResult(fk["child_table"], label, False, str(e)))
            continue

        passed = orphan_count == 0
        detail = f"{orphan_count:,} orphaned rows" if not passed else "All references valid"
        results.append(ValidationResult(fk["child_table"], label, passed, detail))

    return results


def validate_all(con) -> list[ValidationResult]:
    """
    Run all validation checks against all loaded sources.
    Returns a flat list of ValidationResult objects.
    """
    results = []

    for source in SOURCES:
        # Skip optional sources that weren't loaded
        try:
            con.execute(f"SELECT 1 FROM {SCHEMA}.{source['table']} LIMIT 1")
        except Exception:
            continue

        results.append(validate_row_count(con, source))
        results.extend(validate_not_null(con, source))

        pk_result = validate_primary_key(con, source)
        if pk_result:
            results.append(pk_result)

    # Referential integrity (cross-table)
    results.extend(validate_referential_integrity(con))

    return results
