"""
data_ingestion — Load, validate, and prepare raw data for dbt
"""

from data_ingestion.loader import connect, load_all
from data_ingestion.validator import validate_all
