# ══════════════════════════════════════════════════════
# Makefile — Local development shortcuts
# ══════════════════════════════════════════════════════
# Usage:
#   make setup      — full first-time setup
#   make run        — build all models
#   make test       — run all tests
#   make ci         — simulate the full CI pipeline locally
#   make lint       — lint SQL with SQLFluff
#   make docs       — generate and serve docs
#   make clean      — remove build artifacts

.PHONY: setup run test ci lint docs clean fresh validate

# ── First-time setup ──────────────────────────────────
setup:
	pip install dbt-duckdb duckdb sqlfluff
	python setup.py --skip-download
	dbt deps
	dbt seed
	dbt run
	dbt test
	@echo "\n✓ Setup complete. Run 'make docs' to browse the documentation."

# ── Core commands ─────────────────────────────────────
run:
	dbt run

test:
	dbt test

seed:
	dbt seed

# ── Build + test (what you run before pushing) ───────
ci: lint
	dbt seed
	dbt run
	dbt test
	@echo "\n✓ CI simulation passed."

# ── Lint ──────────────────────────────────────────────
lint:
	sqlfluff lint models/ --dialect duckdb --exclude-rules LT05,AM04 --ignore parsing

lint-fix:
	sqlfluff fix models/ --dialect duckdb --exclude-rules LT05,AM04 --ignore parsing

# ── Documentation ─────────────────────────────────────
docs:
	dbt docs generate
	dbt docs serve

# ── Data ingestion ────────────────────────────────────
ingest:
	python run_ingestion.py

validate:
	python run_ingestion.py --validate-only

# ── Selective runs (by domain) ────────────────────────
run-finance:
	dbt run --select tag:finance

run-customer:
	dbt run --select tag:customer

run-trading:
	dbt run --select tag:trading

run-operations:
	dbt run --select tag:operations

test-clothing:
	dbt test --select tag:clothing

# ── Cleanup ───────────────────────────────────────────
clean:
	dbt clean
	rm -f ecommerce.duckdb ecommerce.duckdb.wal

# ── Full fresh rebuild ────────────────────────────────
fresh: clean
	dbt deps
	python run_ingestion.py
	dbt seed
	dbt run
	dbt test
	@echo "\n✓ Fresh build complete."
