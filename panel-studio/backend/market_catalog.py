"""Curated aviation instrument and avionics market reference database.

This is deliberately separate from the installed FlightGear XML catalogue.
A market record is not automatically importable into a cockpit project.
"""
from __future__ import annotations

import json
from pathlib import Path


def build_market_catalogue() -> list[dict]:
    path = Path(__file__).resolve().parent.parent / "data" / "market_instruments.json"
    payload = json.loads(path.read_text(encoding="utf-8"))
    records = payload.get("records", [])
    if not isinstance(records, list):
        raise ValueError("Market catalogue records must be a list")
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
        result.append(item)
    return result
