"""Curated aviation instrument and avionics market reference database.

This is deliberately separate from the installed FlightGear XML catalogue.
A market record is not automatically importable into a cockpit project.
"""
from __future__ import annotations

import json
from pathlib import Path

from .avionics_registry import build_avionics_registry


def build_market_catalogue() -> list[dict]:
    path = Path(__file__).resolve().parent.parent / "data" / "market_instruments.json"
    payload = json.loads(path.read_text(encoding="utf-8"))
    records = payload.get("records", [])
    if not isinstance(records, list):
        raise ValueError("Market catalogue records must be a list")
    registry = build_avionics_registry()
    integration_by_product = {}
    for integration in registry["integrations"]:
        status_fields = {
            "integration_id": integration["id"],
            "flightgear_status": integration["flightgear"]["status"],
            "panel_studio_status": integration["panel_studio"]["status"],
            "panel_trainer_status": integration["panel_trainer"]["status"],
            "integration_family": integration["family"],
        }
        for product_id in integration.get("market_record_ids", []):
            integration_by_product[product_id] = status_fields

    result = []
    for record in records:
        if not isinstance(record, dict) or not record.get("id") or not record.get("name"):
            continue
        item = dict(record)
        item["path"] = item.get("source_urls", [""])[0] if item.get("source_urls") else ""
        item["previewUrl"] = ""
        item["width"] = 0
        item["height"] = 0
        item["layerCount"] = 0
        item["scope"] = "Market database"
        status = integration_by_product.get(item["id"], {
            "integration_id": "",
            "flightgear_status": "not-yet-audited",
            "panel_studio_status": "market-reference-only",
            "panel_trainer_status": "not-implemented",
            "integration_family": "",
        })
        item.update(status)
        result.append(item)
    return result
