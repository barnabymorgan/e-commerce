"""
setup.py — Quick-start entry point
====================================

For the full ingestion pipeline with validation, use:
    python run_ingestion.py

This file is a simplified wrapper for quick setup:
    1. Download Olist CSVs from Kaggle (or use existing ones)
    2. Load into DuckDB via the data_ingestion module
    3. Run validation checks

Usage:
    python setup.py                  # full pipeline
    python setup.py --skip-download  # use existing CSVs in raw_data/
"""

import os
import sys
import zipfile
import argparse

from data_ingestion.source_config import RAW_DATA_DIR

KAGGLE_DATASET = "olistbr/brazilian-ecommerce"


def check_kaggle_credentials():
    """Verify Kaggle API credentials are configured."""
    kaggle_json = os.path.expanduser("~/.kaggle/kaggle.json")
    kaggle_env = os.environ.get("KAGGLE_USERNAME") and os.environ.get("KAGGLE_KEY")

    if not os.path.isfile(kaggle_json) and not kaggle_env:
        print("ERROR: Kaggle API credentials not found.")
        print()
        print("Option 1 — kaggle.json file:")
        print("  1. Go to https://www.kaggle.com/settings")
        print("  2. Scroll to 'API' → click 'Create New Token'")
        print(f"  3. Move the downloaded file to: {kaggle_json}")
        print(f"  4. Run: chmod 600 {kaggle_json}")
        print()
        print("Option 2 — environment variables:")
        print("  export KAGGLE_USERNAME=your_username")
        print("  export KAGGLE_KEY=your_api_key")
        sys.exit(1)


def download_dataset(force=False):
    """Download the Olist dataset from Kaggle and extract CSVs."""
    from kaggle.api.kaggle_api_extended import KaggleApi

    os.makedirs(RAW_DATA_DIR, exist_ok=True)

    existing_csvs = [f for f in os.listdir(RAW_DATA_DIR) if f.endswith(".csv")]
    if len(existing_csvs) >= 7 and not force:
        print(f"Found {len(existing_csvs)} existing CSVs in '{RAW_DATA_DIR}/' — skipping download.")
        print("  (use --force-download to re-download)\n")
        return

    print(f"Downloading dataset: {KAGGLE_DATASET}")
    print(f"Destination: {RAW_DATA_DIR}/\n")

    api = KaggleApi()
    api.authenticate()
    api.dataset_download_files(dataset=KAGGLE_DATASET, path=RAW_DATA_DIR, unzip=False)

    zip_files = [f for f in os.listdir(RAW_DATA_DIR) if f.endswith(".zip")]
    if not zip_files:
        print("ERROR: Download completed but no zip file found.")
        sys.exit(1)

    zip_path = os.path.join(RAW_DATA_DIR, zip_files[0])
    print(f"Extracting {zip_files[0]}...")

    with zipfile.ZipFile(zip_path, "r") as zf:
        csv_members = [m for m in zf.namelist() if m.endswith(".csv")]
        for member in csv_members:
            zf.extract(member, RAW_DATA_DIR)
            print(f"  ✓  {member}")

    os.remove(zip_path)
    print(f"\nExtracted {len(csv_members)} CSV files.\n")


def main():
    parser = argparse.ArgumentParser(description="Quick setup: download + ingest + validate.")
    parser.add_argument("--skip-download", action="store_true", help="Skip Kaggle download.")
    parser.add_argument("--force-download", action="store_true", help="Re-download even if CSVs exist.")
    args = parser.parse_args()

    print("=" * 60)
    print("  Olist E-Commerce Analytics — Setup")
    print("=" * 60)
    print()

    # Step 1: Download
    if not args.skip_download:
        try:
            import kaggle  # noqa: F401
        except ImportError:
            print("Kaggle package not installed. Skipping download.")
            print("Install with: pip install kaggle")
            print("Or place CSVs manually in raw_data/ and run: python setup.py --skip-download\n")
        else:
            check_kaggle_credentials()
            download_dataset(force=args.force_download)

    # Step 2: Load + Validate via data_ingestion module
    from data_ingestion.loader import connect, load_all
    from data_ingestion.validator import validate_all

    con = connect()

    print("Loading sources...")
    load_results = load_all(con)
    loaded = [r for r in load_results if r["status"] == "loaded"]
    print(f"\nLoaded {len(loaded)} tables.\n")

    print("Running validation...")
    val_results = validate_all(con)
    failed = [r for r in val_results if not r.passed]
    for r in val_results:
        print(r)

    if failed:
        print(f"\n⚠  {len(failed)} check(s) failed — review above.\n")
    else:
        print(f"\n✓  All {len(val_results)} checks passed.\n")

    con.close()

    print("Next steps:")
    print("  dbt deps && dbt run && dbt test\n")


if __name__ == "__main__":
    main()
