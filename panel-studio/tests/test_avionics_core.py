import math

import pytest

from backend.avionics_core import (
    FLIGHTGEAR_SIGNAL_SPECS,
    AvionicsSnapshot,
    FlightGearAvionicsAdapter,
    SignalQuality,
)


def _path(key):
    return next(spec.property_path for spec in FLIGHTGEAR_SIGNAL_SPECS if spec.key == key)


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
