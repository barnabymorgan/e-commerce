"""
run_ingestion.py — Main entry point for the data ingestion pipeline
=====================================================================

Orchestrates the full ingestion workflow:
  1. Load CSVs into DuckDB with schema enforcement
  2. Run post-load validation checks
  3. Generate an ingestion report
  4. Exit with appropriate status code

Usage:
    python run_ingestion.py                  # full run (load + validate)
    python run_ingestion.py --validate-only  # validate existing tables
    python run_ingestion.py --skip-validate  # load without validation
"""

import sys
import logging
import argparse
from datetime import datetime

from data_ingestion.loader import connect, load_all
from data_ingestion.validator import validate_all

# ── Logging ─────────────────────────────────────────
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s  %(message)s",
    datefmt="%H:%M:%S",
)
logger = logging.getLogger(__name__)


def print_header(text: str):
    width = 60
    print(f"\n{'═' * width}")
    print(f"  {text}")
    print(f"{'═' * width}\n")


def print_load_report(results: list[dict]):
    """Print a summary table of load results."""
    loaded = [r for r in results if r["status"] == "loaded"]
    skipped = [r for r in results if r["status"] == "skipped"]
    errors = [r for r in results if r["status"] == "error"]

    total_rows = sum(r["row_count"] for r in loaded)

    print(f"  Tables loaded:  {len(loaded)}")
    print(f"  Tables skipped: {len(skipped)}")
    print(f"  Errors:         {len(errors)}")
    print(f"  Total rows:     {total_rows:,}")

    if errors:
        print(f"\n  ⚠  ERRORS:")
        for r in errors:
            print(f"     {r['table']}: {r['message']}")


def print_validation_report(results: list) -> tuple[int, int]:
    """Print validation results and return (passed, failed) counts."""
    passed = [r for r in results if r.passed]
    failed = [r for r in results if not r.passed]

    print(f"  Checks passed:  {len(passed)}")
    print(f"  Checks failed:  {len(failed)}")

    if failed:
        print(f"\n  ⚠  FAILED CHECKS:")
        for r in failed:
            print(f"    {r}")

    return len(passed), len(failed)


def main():
    parser = argparse.ArgumentParser(description="Olist data ingestion pipeline")
    parser.add_argument("--validate-only", action="store_true", help="Skip loading, only validate existing tables")
    parser.add_argument("--skip-validate", action="store_true", help="Load data without running validation")
    args = parser.parse_args()

    start = datetime.now()

    # ── Connect ─────────────────────────────────────
    con = connect()

    # ── Load ────────────────────────────────────────
    if not args.validate_only:
        print_header("PHASE 1: LOADING")
        load_results = load_all(con)
        print_load_report(load_results)

        # Abort if any required source failed
        required_errors = [
            r for r in load_results
            if r["status"] == "error" and r["table"] != "skipped"
        ]
        if required_errors:
            print(f"\n  ✗ Aborting — required sources failed to load.")
            con.close()
            sys.exit(1)
    else:
        print_header("SKIPPING LOAD (--validate-only)")

    # ── Validate ────────────────────────────────────
    if not args.skip_validate:
        print_header("PHASE 2: VALIDATION")
        val_results = validate_all(con)
        passed, failed = print_validation_report(val_results)

        if failed > 0:
            print(f"\n  ⚠  {failed} validation check(s) failed.")
            print(f"     Review the failures above. Data may still be usable")
            print(f"     for development, but these would need fixing in production.")
    else:
        print_header("SKIPPING VALIDATION (--skip-validate)")

    # ── Summary ─────────────────────────────────────
    elapsed = (datetime.now() - start).total_seconds()
    print_header("COMPLETE")
    print(f"  Duration: {elapsed:.1f}s")
    print(f"\n  Next steps:")
    print(f"    dbt deps          # install dbt packages")
    print(f"    dbt debug         # verify DuckDB connection")
    print(f"    dbt run           # build all models")
    print(f"    dbt test          # run all tests")
    print(f"    dbt docs generate # generate documentation site\n")

    con.close()


if __name__ == "__main__":
    main()
