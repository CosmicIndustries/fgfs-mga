import json
from pathlib import Path

from backend.market_catalog import build_market_catalogue


def test_market_catalogue_records_are_searchable_and_source_backed():
    root = Path(__file__).resolve().parents[1]
    source = json.loads((root / "data" / "market_instruments.json").read_text())
    items = build_market_catalogue()
    source_ids = {record["id"] for record in source["sources"]}
    assert len(items) == source["record_count"]
    assert len({item["id"] for item in items}) == len(items)
    assert all(item.get("search_text") for item in items)
    assert all(item.get("source_urls") for item in items)
    assert all(set(item.get("source_ids", [])) <= source_ids for item in items)
    assert source["product_record_count"] == sum(item["record_kind"] == "product" for item in items)
    assert source["indicator_type_count"] == sum(item["record_kind"] == "indicator_type" for item in items)


def test_market_catalogue_includes_new_current_and_legacy_families():
    ids = {item["id"] for item in build_market_catalogue()}
    expected = {
        "garmin-axis-gdu116c",
        "mci-flex-md23-1",
        "radiant-raoa-22-2026",
        "levil-ilevil-3-aw",
        "mgl-iefis-g4-full",
        "type-hydraulic-pressure",
    }
    assert expected <= ids
