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


def test_g5000h_is_a_distinct_rotorcraft_target_not_a_g1000_port():
    entries = {item["id"]: item for item in build_avionics_registry()["integrations"]}
    g5000h = entries["garmin-g5000h-uh60"]
    assert g5000h["market_record_ids"] == ["garmin-g5000h"]
    assert g5000h["flightgear"]["status"] == "not-yet-audited"
    assert g5000h["panel_studio"]["status"] == "layout-profile-only"
    assert g5000h["panel_trainer"]["status"] == "offline-curriculum"

    gra = entries["garmin-gra5500"]
    assert gra["market_record_ids"] == ["garmin-gra5500"]
    assert gra["panel_studio"]["status"] == "market-reference-only"
    assert gra["panel_trainer"]["status"] == "offline-curriculum"


def test_cross_oem_profiles_have_product_level_layout_only_status():
    entries = {item["id"]: item for item in build_avionics_registry()["integrations"]}
    expected = {
        "honeywell-anthem": ["honeywell-anthem"],
        "honeywell-primus-epic-pc24": ["honeywell-primus-epic-2"],
        "honeywell-primus-apex": ["honeywell-primus-apex"],
        "collins-pro-line-fusion": ["collins-pro-line-fusion"],
        "universal-insight": ["universal-insight"],
        "genesys-avionics-suite": [
            "genesys-avionics-suite", "genesys-idu-1380", "genesys-idu-680", "genesys-idu-450"
        ],
        "thales-meghas": ["thales-meghas"],
        "thales-flytx-guepard": ["thales-flytx"],
        "astronautics-badger-pro-plus": ["astronautics-badger-pro-plus"],
    }
    for integration_id, product_ids in expected.items():
        item = entries[integration_id]
        assert item["market_record_ids"] == product_ids
        assert item["flightgear"]["status"] == "not-yet-audited"
        assert item["panel_studio"]["status"] == "layout-profile-only"
        assert item["panel_trainer"]["status"] == "offline-curriculum"
        assert "panel-studio/data/display_styles.json" in item["panel_studio"]["evidence_paths"]


def test_thales_iesi_and_boeing_bfms_have_separate_layout_profiles():
    entries = {item["id"]: item for item in build_avionics_registry()["integrations"]}
    expected = {
        "thales-iesi": ["thales-iesi"],
        "boeing-bfms-737": ["boeing-bfms-737"],
    }
    for integration_id, product_ids in expected.items():
        item = entries[integration_id]
        assert item["market_record_ids"] == product_ids
        assert item["flightgear"]["status"] == "not-yet-audited"
        assert item["panel_studio"]["status"] == "layout-profile-only"
        assert item["panel_trainer"]["status"] == "offline-curriculum"


def test_safran_platform_is_recorded_as_a_systems_stack_not_a_display_profile():
    entries = {item["id"]: item for item in build_avionics_registry()["integrations"]}
    safran = entries["safran-electronics-defense"]
    assert safran["panel_studio"]["status"] == "market-reference-only"
    notes = safran["panel_studio"]["notes"]
    assert "UCAP" in notes and "APIRS" in notes and "SkyNaute" in notes and "AFCS" in notes
    assert "not a cockpit-display family" in notes


def test_all_oem_panel_trainer_entries_have_offline_curriculum_evidence():
    entries = {item["id"]: item for item in build_avionics_registry()["integrations"]}
    expected = {
        "garmin-g5000h-uh60", "garmin-gra5500",
        "honeywell-anthem", "honeywell-primus-epic-pc24", "honeywell-primus-apex",
        "collins-pro-line-fusion", "universal-insight", "genesys-avionics-suite",
        "thales-meghas", "thales-flytx-guepard", "thales-iesi",
        "astronautics-badger-pro-plus", "boeing-bfms-737", "safran-electronics-defense",
    }
    for integration_id in expected:
        item = entries[integration_id]
        assert item["panel_trainer"]["status"] == "offline-curriculum"
        assert "panel-studio/data/oem_avionics_courses.json" in item["panel_trainer"]["evidence_paths"]


def test_oem_curriculum_covers_each_published_profile_and_product_reference():
    from backend.cockpit_profiles import load_styles
    from backend.trainer import build_oem_trainer_courses

    courses = build_oem_trainer_courses()
    styles = load_styles()
    registry = {item["id"]: item for item in build_avionics_registry()["integrations"]}
    assert len(courses) == 18
    assert sum(len(course["lessons"]) for course in courses) == 54
    assert len({course["id"] for course in courses}) == len(courses)

    for course in courses:
        assert course["source_urls"]
        assert course["scope_warning"]
        if course["display_style_id"]:
            assert course["display_style_id"] in styles
        for product_id in course["market_record_ids"]:
            assert any(product_id in item.get("market_record_ids", []) for item in registry.values())

    covered = {
        "garmin-g5000h-uh60", "garmin-gra5500", "honeywell-anthem",
        "honeywell-primus-epic-pc24", "honeywell-primus-apex",
        "collins-pro-line-fusion", "universal-insight", "genesys-avionics-suite",
        "thales-meghas", "thales-flytx-guepard", "thales-iesi",
        "astronautics-badger-pro-plus", "boeing-bfms-737", "safran-systems-stack", "honeywell-primus-legacy-1000-2000",
        "collins-pro-line21-fcs7000", "universal-uns1-fms", "thales-fms200-topaxyz",
    }
    assert {course["id"] for course in courses} == covered


def test_remaining_oem_fms_and_flight_control_products_have_dedicated_curricula():
    entries = {item["id"]: item for item in build_avionics_registry()["integrations"]}
    expected = {
        "honeywell-primus-legacy-1000-2000": [
            "honeywell-primus-1000", "honeywell-primus-2000"
        ],
        "collins-pro-line21-fcs7000": ["collins-pro-line-21", "collins-fcs-7000"],
        "universal-uns1-fms": ["universal-uns-1fw", "universal-uns-1ew", "universal-uns-1lw"],
        "thales-fms200-topaxyz": ["thales-fms200", "thales-topaxyz"],
    }
    for integration_id, products in expected.items():
        item = entries[integration_id]
        assert item["market_record_ids"] == products
        assert item["flightgear"]["status"] == "not-yet-audited"
        assert item["panel_studio"]["status"] == "market-reference-only"
        assert item["panel_trainer"]["status"] == "offline-curriculum"
