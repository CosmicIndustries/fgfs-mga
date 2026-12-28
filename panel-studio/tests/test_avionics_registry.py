import json
from pathlib import Path

import pytest

from backend.avionics_registry import (
    SURFACES,
    build_avionics_registry,
    integrations_for_surface,
)


def test_avionics_registry_is_unique_and_references_real_catalogue_products():
    root = Path(__file__).resolve().parents[1]
    registry = build_avionics_registry()
    market = json.loads((root / "data" / "market_instruments.json").read_text())
    product_ids = {
        item["id"] for item in market["records"]
        if item.get("record_kind") == "product"
    }
    entries = registry["integrations"]
    assert len({item["id"] for item in entries}) == len(entries)
    assert all(set(item.get("market_record_ids", [])) <= product_ids for item in entries)
    assert all(all(surface in item for surface in SURFACES) for item in entries)


def test_registry_distinguishes_native_runtime_from_reference_only_products():
    entries = {item["id"]: item for item in build_avionics_registry()["integrations"]}
    assert entries["garmin-fg1000"]["flightgear"]["status"] == "native-runtime"
    assert entries["garmin-fg1000"]["panel_trainer"]["status"] == "offline-curriculum"
    assert entries["honeywell-aerospace"]["panel_studio"]["status"] == "market-reference-only"
    assert entries["honeywell-aerospace"]["flightgear"]["status"] == "not-yet-audited"


def test_integrations_for_surface_adds_surface_status():
    records = integrations_for_surface("panel-trainer")
    assert records
    assert all(item["surface_status"] == item["panel_trainer"]["status"] for item in records)


def test_unknown_surface_is_rejected():
    with pytest.raises(ValueError):
        integrations_for_surface("everything")
