"""Evidence-checked avionics integration register for MGA Studio.

Market catalogue records describe real-world products; this registry separately tracks
what has actually been inspected or implemented across FlightGear, Panel Studio and
Panel Trainer. It deliberately distinguishes unknown from absent.
"""
from __future__ import annotations

import json
from pathlib import Path

REGISTRY_PATH = Path(__file__).resolve().parent.parent / "data" / "avionics_integrations.json"
MARKET_CATALOG_PATH = Path(__file__).resolve().parent.parent / "data" / "market_instruments.json"
SURFACES = ("flightgear", "panel_studio", "panel_trainer")


def build_avionics_registry() -> dict:
    """Load and validate the avionics integration register and product references."""
    registry = json.loads(REGISTRY_PATH.read_text(encoding="utf-8"))
    market = json.loads(MARKET_CATALOG_PATH.read_text(encoding="utf-8"))
    if registry.get("schema_version") != "1.0":
        raise ValueError("Unsupported avionics registry schema version")
    integrations = registry.get("integrations")
    if not isinstance(integrations, list):
        raise ValueError("Avionics registry integrations must be a list")

    known_statuses = set(registry.get("status_legend", {}))
    product_ids = {
        item.get("id") for item in market.get("records", [])
        if item.get("record_kind") == "product"
    }
    ids = set()
    for item in integrations:
        item_id = item.get("id")
        if not item_id or item_id in ids:
            raise ValueError(f"Missing or duplicate avionics integration id: {item_id!r}")
        ids.add(item_id)
        for market_id in item.get("market_record_ids", []):
            if market_id not in product_ids:
                raise ValueError(f"{item_id}: unknown market record id {market_id!r}")
        for surface in SURFACES:
            detail = item.get(surface)
            if not isinstance(detail, dict):
                raise ValueError(f"{item_id}: missing {surface} status")
            status = detail.get("status")
            if status not in known_statuses:
                raise ValueError(f"{item_id}: unknown {surface} status {status!r}")
            evidence = detail.get("evidence_paths", [])
            if not isinstance(evidence, list) or not all(isinstance(path, str) for path in evidence):
                raise ValueError(f"{item_id}: {surface} evidence_paths must be a list of strings")
    return registry


def integrations_for_surface(surface: str) -> list[dict]:
    """Return integrations annotated with the status for one supported surface."""
    key = (surface or "").strip().lower().replace("-", "_")
    if key not in SURFACES:
        raise ValueError(f"surface must be one of: {', '.join(SURFACES)}")
    records = build_avionics_registry()["integrations"]
    return [
        {**item, "surface_status": item[key]["status"]}
        for item in records
    ]
