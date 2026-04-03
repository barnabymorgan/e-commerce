"""
loader.py — Load CSVs into DuckDB with schema enforcement
===========================================================

Responsibilities:
  - Reads CSVs from raw_data/ into DuckDB under the 'raw' schema
  - Enforces column types defined in source_config.py
  - Drops and recreates tables on each run (full refresh)
  - Returns load results for downstream validation
"""

import os
import duckdb
import logging

from data_ingestion.source_config import SOURCES, SCHEMA, RAW_DATA_DIR, DB_PATH

logger = logging.getLogger(__name__)


def connect():
    """Create or connect to the DuckDB database."""
    con = duckdb.connect(DB_PATH)
    con.execute(f"CREATE SCHEMA IF NOT EXISTS {SCHEMA}")
    logger.info(f"Connected to {DB_PATH}")
    return con


def build_cast_columns(columns: dict) -> str:
    """
    Build a SELECT clause that casts each column to its defined type.
    This enforces the schema at load time rather than hoping
    DuckDB's auto-detection gets it right.
    """
    casts = []
    for col_name, col_type in columns.items():
        casts.append(f'TRY_CAST("{col_name}" AS {col_type}) AS "{col_name}"')
    return ", ".join(casts)


def load_source(con, source: dict) -> dict:
    """
    Load a single CSV into DuckDB.

    Returns a result dict with:
      - table:     fully qualified table name
      - status:    'loaded' | 'skipped' | 'error'
      - row_count: number of rows loaded (0 if skipped/error)
      - message:   human-readable status message
    """
    csv_path = os.path.join(RAW_DATA_DIR, source["csv_file"])
    full_table = f'{SCHEMA}.{source["table"]}'

    # ── Check file exists ───────────────────────────
    if not os.path.isfile(csv_path):
        status = "error" if source["required"] else "skipped"
        msg = f"{'MISSING (required)' if source['required'] else 'Not found (optional)'}: {source['csv_file']}"
        logger.warning(msg)
        return {"table": full_table, "status": status, "row_count": 0, "message": msg}

    try:
        # ── Drop existing table ─────────────────────
        con.execute(f"DROP TABLE IF EXISTS {full_table}")

        # ── Load with schema enforcement ────────────
        cast_clause = build_cast_columns(source["columns"])
        sql = f"""
            CREATE TABLE {full_table} AS
            SELECT {cast_clause}
            FROM read_csv_auto('{csv_path}', header=true, sample_size=-1)
        """
        con.execute(sql)

        row_count = con.execute(f"SELECT count(*) FROM {full_table}").fetchone()[0]
        msg = f"Loaded {row_count:,} rows"
        logger.info(f"  ✓ {full_table:<30s}  {msg}")

        return {"table": full_table, "status": "loaded", "row_count": row_count, "message": msg}

    except Exception as e:
        msg = f"LOAD FAILED: {str(e)}"
        logger.error(f"  ✗ {full_table:<30s}  {msg}")
        return {"table": full_table, "status": "error", "row_count": 0, "message": msg}


def load_all(con=None) -> list[dict]:
    """
    Load all sources defined in source_config.py.
    Returns a list of result dicts (one per source).
    """
    if con is None:
        con = connect()

    results = []
    for source in SOURCES:
        result = load_source(con, source)
        results.append(result)

    return results
