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
        "honeywell-anthem",
        "honeywell-primus-epic-2",
        "collins-pro-line-fusion",
        "universal-insight",
        "genesys-idu-680",
        "thales-meghas",
        "thales-flytx",
        "astronautics-badger-pro-plus",
        "safran-ucap",
        "boeing-bfms-737",
        "garmin-g5000h",
        "garmin-gra5500",
    }
    assert expected <= ids



def test_market_catalogue_marks_announced_systems_separately():
    root = Path(__file__).resolve().parents[1]
    source = json.loads((root / "data" / "market_instruments.json").read_text())
    records = {record["id"]: record for record in source["records"]}
    assert "manufacturer-announced" in source["status_legend"]
    assert records["thales-flytx"]["market_status"] == "manufacturer-announced"
    assert records["honeywell-anthem"]["market_status"] == "manufacturer-listed-verify-variant"



def test_market_catalogue_exposes_independent_integration_statuses():
    from backend.market_catalog import build_market_catalogue

    items = {item["id"]: item for item in build_market_catalogue()}
    g1000 = items["garmin-g1000-nxi"]
    honeywell = items["honeywell-anthem"]
    assert g1000["flightgear_status"] == "native-runtime"
    assert honeywell["flightgear_status"] == "not-yet-audited"
    assert honeywell["panel_studio_status"] == "layout-profile-only"
    assert honeywell["panel_trainer_status"] == "offline-curriculum"
    # A market record without its own layout profile remains reference-only.
    gra = items["garmin-gra5500"]
    assert gra["panel_studio_status"] == "market-reference-only"
    assert gra["panel_trainer_status"] == "offline-curriculum"


def test_oem_display_profiles_and_trainer_statuses_are_exposed_in_market_catalogue():
    items = {item["id"]: item for item in build_market_catalogue()}
    expected = [
        "garmin-g5000h", "garmin-gra5500", "honeywell-anthem", "honeywell-primus-epic-2",
        "honeywell-primus-apex", "collins-pro-line-fusion", "universal-insight",
        "genesys-avionics-suite", "thales-meghas", "thales-flytx", "thales-iesi",
        "astronautics-badger-pro-plus", "boeing-bfms-737", "safran-ucap",
        "safran-apirs", "safran-skynaute", "safran-helicopter-afcs",
        "honeywell-primus-1000", "honeywell-primus-2000", "collins-pro-line-21",
        "collins-fcs-7000", "universal-uns-1fw", "universal-uns-1ew", "universal-uns-1lw",
        "thales-fms200", "thales-topaxyz",
    ]
    for product_id in expected:
        assert items[product_id]["panel_trainer_status"] == "offline-curriculum"
