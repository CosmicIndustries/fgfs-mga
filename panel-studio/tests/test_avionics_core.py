import math

import pytest

from backend.avionics_core import (
    FLIGHTGEAR_SIGNAL_SPECS,
    AvionicsSnapshot,
    FlightGearAvionicsAdapter,
    SignalQuality,
    DEFAULT_TELEMETRY_KEYS,
    OPTIONAL_TELEMETRY_KEYS,
    G1000_PFD_LIVE_BINDINGS,
    G5_LIVE_BINDINGS,
    merge_g1000_pfd_live_snapshot,
    merge_g5_live_snapshot,
    flightgear_protocol_type_and_format,
    parse_generic_protocol_packet,
)


def _path(key):
    return next(spec.property_path for spec in FLIGHTGEAR_SIGNAL_SPECS if spec.key == key)


def _legacy_telemetry_paths():
    return [_path(key) for key in DEFAULT_TELEMETRY_KEYS + OPTIONAL_TELEMETRY_KEYS]


def test_adapter_normalizes_vertical_speed_and_wraps_heading():
    adapter = FlightGearAvionicsAdapter()
    state = adapter.adapt({
        _path("vertical_speed"): 10.0,
        _path("heading"): 370.0,
        _path("indicated_heading"): -10.0,
    })
    assert isinstance(state, AvionicsSnapshot)
    assert state.numeric("vertical_speed") == 600.0
    assert state.numeric("heading") == 10.0
    assert state.numeric("indicated_heading") == 350.0
    assert state.get("vertical_speed").unit == "ft/min"
    assert state.get("vertical_speed").raw_value == 10.0


def test_missing_data_is_unavailable_not_zero():
    state = FlightGearAvionicsAdapter().adapt({})
    assert state.numeric("airspeed") is None
    assert state.get("airspeed").quality is SignalQuality.UNAVAILABLE
    assert state.get("airspeed").value is None


@pytest.mark.parametrize("bad", [True, "42", float("nan"), float("inf"), -float("inf")])
def test_invalid_values_are_not_forwarded_as_valid(bad):
    state = FlightGearAvionicsAdapter().adapt({_path("airspeed"): bad})
    item = state.get("airspeed")
    assert item.quality is SignalQuality.INVALID
    assert item.value is None
    assert state.numeric("airspeed") is None


def test_stale_snapshot_marks_valid_values_stale():
    adapter = FlightGearAvionicsAdapter(stale_after=3.0)
    state = adapter.adapt({_path("airspeed"): 100.0}, received_at=10.0, now=13.5)
    assert state.age_seconds == 3.5
    assert state.get("airspeed").quality is SignalQuality.STALE
    assert state.numeric("airspeed") is None


def test_fresh_snapshot_remains_valid_and_serializable():
    adapter = FlightGearAvionicsAdapter()
    state = adapter.adapt({_path("airspeed"): 101.25}, received_at=10.0, now=12.0)
    assert state.numeric("airspeed") == 101.25
    encoded = state.to_dict()
    assert encoded["schema_version"] == "1.0"
    assert encoded["values"]["airspeed"]["quality"] == "valid"
    assert encoded["values"]["airspeed"]["property_path"] == _path("airspeed")


def test_adapter_rejects_mismatched_timestamps_and_duplicate_specs():
    adapter = FlightGearAvionicsAdapter()
    with pytest.raises(ValueError):
        adapter.adapt({}, received_at=1.0)
    with pytest.raises(ValueError):
        FlightGearAvionicsAdapter(specs=(FLIGHTGEAR_SIGNAL_SPECS[0], FLIGHTGEAR_SIGNAL_SPECS[0]))


def test_adapter_rejects_non_mapping_input_and_invalid_age_threshold():
    with pytest.raises(TypeError):
        FlightGearAvionicsAdapter().adapt([])  # type: ignore[arg-type]
    with pytest.raises(ValueError):
        FlightGearAvionicsAdapter(stale_after=0.0)



def test_scaled_overflow_is_marked_invalid():
    import sys

    state = FlightGearAvionicsAdapter().adapt({
        _path("vertical_speed"): sys.float_info.max,
    })
    item = state.get("vertical_speed")
    assert item.quality is SignalQuality.INVALID
    assert item.value is None


def test_non_finite_monotonic_timestamps_are_rejected():
    with pytest.raises(ValueError):
        FlightGearAvionicsAdapter().adapt(
            {}, received_at=1.0, now=float("inf")
        )



def test_indicated_airspeed_is_a_distinct_flightgear_signal():
    assert _path("indicated_airspeed") == "/instrumentation/airspeed-indicator/indicated-speed-kt"
    assert ("airspeed", "indicated_airspeed") in G1000_PFD_LIVE_BINDINGS


def test_generic_protocol_parser_accepts_legacy_17_channel_packets():
    paths = _legacy_telemetry_paths()
    parsed = parse_generic_protocol_packet(
        "\t".join(str(index + 1) for index in range(17)),
        paths,
        required_fields=17,
    )
    assert len(parsed) == len(paths)
    assert parsed[_path("elapsed_time")] == 17.0
    assert parsed[_path("indicated_airspeed")] is None


def test_generic_protocol_parser_reads_optional_ias_and_rejects_bad_numbers():
    paths = _legacy_telemetry_paths()
    packet = "\t".join([str(index + 1) for index in range(17)] + ["NaN"])
    parsed = parse_generic_protocol_packet(packet, paths, required_fields=17)
    assert parsed[_path("indicated_airspeed")] is None

    packet = "\t".join([str(index + 1) for index in range(17)] + ["96.5"])
    parsed = parse_generic_protocol_packet(packet, paths, required_fields=17)
    assert parsed[_path("indicated_airspeed")] == 96.5


def test_generic_protocol_parser_preserves_blank_leading_fields():
    paths = _legacy_telemetry_paths()
    packet = "\t".join([""] + [str(index + 1) for index in range(17)])
    parsed = parse_generic_protocol_packet(packet, paths, required_fields=17)
    assert parsed[_path("airspeed")] is None
    assert parsed[_path("altitude")] == 1.0
    assert parsed[_path("indicated_airspeed")] == 17.0


def test_generic_protocol_parser_rejects_short_packets_and_duplicate_paths():
    with pytest.raises(ValueError):
        parse_generic_protocol_packet("1\t2", ["/a", "/b", "/c"], required_fields=3)
    with pytest.raises(ValueError):
        parse_generic_protocol_packet("1\t2", ["/a", "/a"], required_fields=1)


def test_g1000_live_import_uses_indicated_not_generic_airspeed():
    snapshot = {
        "values": {
            "airspeed": {"quality": "valid", "value": 120.0},
            "indicated_airspeed": {"quality": "valid", "value": 92.0},
        }
    }
    merged, applied, skipped = merge_g1000_pfd_live_snapshot(
        snapshot,
        {"airspeed": 77.0, "tas": 101.0},
    )
    assert merged["airspeed"] == 92.0
    assert merged["tas"] == 101.0
    assert "airspeed" in applied
    assert skipped


def test_g1000_live_import_preserves_missing_stale_and_invalid_trainer_values():
    snapshot = {
        "values": {
            "pitch": {"quality": "valid", "value": 4.0},
            "roll": {"quality": "stale", "value": 18.0},
            "indicated_airspeed": {"quality": "unavailable", "value": None},
            "indicated_altitude": {"quality": "invalid", "value": None},
            "vertical_speed": {"quality": "valid", "value": 300.0},
            "indicated_heading": {"quality": "valid", "value": 270.0},
            "altimeter_setting": {"quality": "valid", "value": 30.12},
            "groundspeed": {"quality": "valid", "value": 88.0},
        }
    }
    base = {
        "pitch": 0.0, "roll": -2.0, "airspeed": 75.0,
        "altitude": 3500.0, "vsi": 0.0, "heading": 180.0,
        "baro": 29.92, "groundspeed": 70.0,
        "selectedAltitude": 4500.0, "headingBug": 240.0,
        "slip": 0.1, "cdiSource": "NAV1",
    }
    merged, applied, skipped = merge_g1000_pfd_live_snapshot(snapshot, base)
    assert merged["pitch"] == 4.0
    assert merged["roll"] == -2.0
    assert merged["airspeed"] == 75.0
    assert merged["altitude"] == 3500.0
    assert merged["vsi"] == 300.0
    assert merged["heading"] == 270.0
    assert merged["baro"] == 30.12
    assert merged["groundspeed"] == 88.0
    assert merged["selectedAltitude"] == 4500.0
    assert merged["headingBug"] == 240.0
    assert merged["slip"] == 0.1
    assert merged["cdiSource"] == "NAV1"
    assert set(skipped) == {"roll", "indicated_airspeed", "indicated_altitude"}
    assert set(applied) == {"pitch", "vsi", "heading", "baro", "groundspeed"}


def test_g1000_live_import_rejects_non_mapping_inputs():
    with pytest.raises(TypeError):
        merge_g1000_pfd_live_snapshot([], {})  # type: ignore[arg-type]
    with pytest.raises(TypeError):
        merge_g1000_pfd_live_snapshot({}, [])  # type: ignore[arg-type]


def test_g5_live_import_uses_same_quality_gated_indications():
    snapshot = {
        "values": {
            "pitch": {"quality": "valid", "value": 5.0},
            "roll": {"quality": "valid", "value": -12.0},
            "indicated_airspeed": {"quality": "valid", "value": 88.0},
            "indicated_altitude": {"quality": "valid", "value": 4200.0},
            "indicated_heading": {"quality": "valid", "value": 273.0},
            "groundspeed": {"quality": "valid", "value": 82.0},
            "altimeter_setting": {"quality": "valid", "value": 30.01},
        }
    }
    base = {
        "powered": True, "pitch": 0.0, "roll": 0.0, "airspeed": 76.0,
        "altitude": 3000.0, "heading": 180.0, "groundspeed": 72.0,
        "baro": 29.92, "slip": 0.2, "selectedAltitude": 5000.0,
    }
    merged, applied, skipped = merge_g5_live_snapshot(snapshot, base)
    assert merged["pitch"] == 5.0
    assert merged["roll"] == -12.0
    assert merged["airspeed"] == 88.0
    assert merged["altitude"] == 4200.0
    assert merged["heading"] == 273.0
    assert merged["groundspeed"] == 82.0
    assert merged["baro"] == 30.01
    assert merged["slip"] == 0.2
    assert merged["selectedAltitude"] == 5000.0
    assert set(applied) == {target for target, _source in G5_LIVE_BINDINGS}
    assert skipped == []


def test_g5_live_import_leaves_unavailable_values_unchanged():
    snapshot = {
        "values": {
            "pitch": {"quality": "valid", "value": 7.0},
            "indicated_airspeed": {"quality": "stale", "value": 100.0},
        }
    }
    base = {"pitch": 0.0, "airspeed": 73.0, "slip": -0.1}
    merged, applied, skipped = merge_g5_live_snapshot(snapshot, base)
    assert merged["pitch"] == 7.0
    assert merged["airspeed"] == 73.0
    assert merged["slip"] == -0.1
    assert applied == ["pitch"]
    assert "indicated_airspeed" in skipped



def test_engine_fuel_electrical_fdlas_and_radar_signals_are_optional_channels():
    keys = {spec.key for spec in FLIGHTGEAR_SIGNAL_SPECS}
    expected = {
        "engine0_rpm", "engine0_fuel_flow_gph", "engine0_oil_pressure_psi",
        "engine0_cht_degf", "engine1_rpm", "fuel_total_gal_us",
        "electrical_battery_supplier", "electrical_bus_essential",
        "fdlas_normal_g", "fdlas_phase", "wxradar_mode", "wxradar_status",
    }
    expected_optional = keys - set(DEFAULT_TELEMETRY_KEYS)
    assert expected <= keys
    assert expected <= set(OPTIONAL_TELEMETRY_KEYS)
    assert set(OPTIONAL_TELEMETRY_KEYS) == expected_optional
    assert len(DEFAULT_TELEMETRY_KEYS) == 17


def test_string_channels_are_preserved_without_becoming_numeric():
    adapter = FlightGearAvionicsAdapter()
    state = adapter.adapt({
        _path("wxradar_mode"): "WX",
        _path("wxradar_source"): "synthetic",
    })
    assert state.get("wxradar_mode").value == "WX"
    assert state.get("wxradar_mode").quality is SignalQuality.VALID
    assert state.get("wxradar_source").value == "synthetic"
    assert state.numeric("wxradar_mode") is None


def test_packet_parser_supports_exact_string_fields_and_numeric_channels():
    paths = [
        _path("airspeed"),
        _path("wxradar_mode"),
        _path("wxradar_source"),
    ]
    parsed = parse_generic_protocol_packet(
        "104.5\tWX\tlive",
        paths,
        required_fields=1,
        string_fields=paths[1:],
    )
    assert parsed[paths[0]] == 104.5
    assert parsed[paths[1]] == "WX"
    assert parsed[paths[2]] == "live"


def test_packet_parser_keeps_blank_string_fields_unavailable():
    paths = [_path("wxradar_mode"), _path("wxradar_source")]
    parsed = parse_generic_protocol_packet(
        "WX\t",
        paths,
        required_fields=1,
        string_fields=paths,
    )
    assert parsed[paths[0]] == "WX"
    assert parsed[paths[1]] is None


def test_generic_protocol_type_and_ascii_format_match_value_type():
    assert flightgear_protocol_type_and_format("float") == ("float", "%.6f")
    assert flightgear_protocol_type_and_format("string") == ("string", "%s")
    with pytest.raises(ValueError):
        flightgear_protocol_type_and_format("double")


def test_engine_property_paths_use_flightgear_piston_names():
    assert _path("engine0_mp_inhg") == "/engines/engine[0]/mp-inhg"
    assert _path("engine1_mp_inhg") == "/engines/engine[1]/mp-inhg"
    assert _path("engine0_oil_temp_degf") == "/engines/engine[0]/oil-temperature-degf"
    assert _path("engine0_cht_degf") == "/engines/engine[0]/cht-degf"
