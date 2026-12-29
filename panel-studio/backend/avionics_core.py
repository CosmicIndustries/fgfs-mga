"""Manufacturer-neutral avionics state contract and FlightGear read adapter.

This module is intentionally Qt-free. It consumes read-only FlightGear property
telemetry and produces a normalized state model suitable for Panel Studio,
Panel Trainer and manufacturer-specific display adapters. It never writes
FlightGear properties or issues aircraft-control commands.
"""
from __future__ import annotations

from dataclasses import asdict, dataclass
from enum import Enum
import math
from typing import Mapping


class SignalQuality(str, Enum):
    """Quality state for one normalized avionics indication."""

    VALID = "valid"
    INVALID = "invalid"
    UNAVAILABLE = "unavailable"
    STALE = "stale"


@dataclass(frozen=True)
class SignalSpec:
    """Exact FlightGear source property and normalized display contract."""

    key: str
    label: str
    property_path: str
    source_unit: str
    unit: str
    scale: float = 1.0
    wrap: float | None = None
    value_type: str = "float"


@dataclass(frozen=True)
class AvionicsValue:
    """One value with its source and quality; missing data is never fabricated."""

    key: str
    label: str
    value: float | str | None
    unit: str
    quality: SignalQuality
    source: str
    property_path: str
    raw_value: float | str | None = None

    def to_dict(self) -> dict:
        result = asdict(self)
        result["quality"] = self.quality.value
        return result


@dataclass(frozen=True)
class AvionicsSnapshot:
    """Immutable, manufacturer-neutral snapshot of flight/engine state."""

    source: str
    values: Mapping[str, AvionicsValue]
    age_seconds: float | None = None

    def get(self, key: str) -> AvionicsValue | None:
        return self.values.get(key)

    def numeric(self, key: str) -> float | None:
        item = self.get(key)
        if item is None or item.quality is not SignalQuality.VALID:
            return None
        return item.value if isinstance(item.value, (int, float)) else None

    def to_dict(self) -> dict:
        return {
            "schema_version": "1.0",
            "source": self.source,
            "age_seconds": self.age_seconds,
            "values": {key: item.to_dict() for key, item in self.values.items()},
        }


# Canonical FlightGear property sources; FlightGearTelemetry derives its UDP
# channel table from this schema. Generic and indicated values stay distinct.
FLIGHTGEAR_SIGNAL_SPECS: tuple[SignalSpec, ...] = (
    SignalSpec("airspeed", "Airspeed", "/velocities/airspeed-kt", "kt", "kt"),
    # IAS is a separate instrument indication; never infer it from generic airspeed.
    SignalSpec("indicated_airspeed", "Indicated airspeed", "/instrumentation/airspeed-indicator/indicated-speed-kt", "kt", "kt"),
    SignalSpec("altitude", "Position altitude", "/position/altitude-ft", "ft", "ft"),
    SignalSpec("vertical_speed", "Vertical speed", "/velocities/vertical-speed-fps", "ft/s", "ft/min", 60.0),
    SignalSpec("groundspeed", "Groundspeed", "/velocities/groundspeed-kt", "kt", "kt"),
    SignalSpec("heading", "Heading", "/orientation/heading-deg", "deg", "deg", wrap=360.0),
    SignalSpec("pitch", "Pitch", "/orientation/pitch-deg", "deg", "deg"),
    SignalSpec("roll", "Roll", "/orientation/roll-deg", "deg", "deg"),
    SignalSpec("indicated_heading", "Indicated heading", "/instrumentation/heading-indicator/indicated-heading-deg", "deg", "deg", wrap=360.0),
    SignalSpec("indicated_altitude", "Indicated altitude", "/instrumentation/altimeter/indicated-altitude-ft", "ft", "ft"),
    SignalSpec("altimeter_setting", "Altimeter setting", "/instrumentation/altimeter/setting-inhg", "inHg", "inHg"),
    SignalSpec("engine_rpm", "Engine RPM", "/engines/engine/rpm", "rpm", "rpm"),
    SignalSpec("manifold_pressure", "Manifold pressure", "/engines/engine/manifold-pressure-inhg", "inHg", "inHg"),
    SignalSpec("throttle", "Throttle", "/controls/engines/engine[0]/throttle", "ratio", "ratio"),
    SignalSpec("aileron", "Aileron", "/controls/flight/aileron", "ratio", "ratio"),
    SignalSpec("elevator", "Elevator", "/controls/flight/elevator", "ratio", "ratio"),
    SignalSpec("rudder", "Rudder", "/controls/flight/rudder", "ratio", "ratio"),
    SignalSpec("elapsed_time", "Elapsed simulation time", "/sim/time/elapsed-sec", "s", "s"),
    # Optional engine channels (engine[0]/engine[1]); absent engines remain unavailable.
    SignalSpec("engine0_rpm", "Engine 1 RPM", "/engines/engine[0]/rpm", "rpm", "rpm"),
    SignalSpec("engine0_mp_inhg", "Engine 1 manifold pressure", "/engines/engine[0]/mp-inhg", "inHg", "inHg"),
    SignalSpec("engine0_fuel_flow_gph", "Engine 1 fuel flow", "/engines/engine[0]/fuel-flow-gph", "US gal/h", "US gal/h"),
    SignalSpec("engine0_fuel_flow_pph", "Engine 1 fuel mass flow", "/engines/engine[0]/fuel-flow_pph", "lb/h", "lb/h"),
    SignalSpec("engine0_oil_temp_degf", "Engine 1 oil temperature", "/engines/engine[0]/oil-temperature-degf", "°F", "°F"),
    SignalSpec("engine0_oil_pressure_psi", "Engine 1 oil pressure", "/engines/engine[0]/oil-pressure-psi", "psi", "psi"),
    SignalSpec("engine0_cht_degf", "Engine 1 cylinder head temperature", "/engines/engine[0]/cht-degf", "°F", "°F"),
    SignalSpec("engine0_egt_degf", "Engine 1 exhaust gas temperature", "/engines/engine[0]/egt-degf", "°F", "°F"),
    SignalSpec("engine0_n1", "Engine 1 N1", "/engines/engine[0]/n1", "%", "%"),
    SignalSpec("engine0_n2", "Engine 1 N2", "/engines/engine[0]/n2", "%", "%"),
    SignalSpec("engine0_epr", "Engine 1 EPR", "/engines/engine[0]/epr", "ratio", "ratio"),
    SignalSpec("engine0_running", "Engine 1 running state", "/engines/engine[0]/running", "bool", "bool"),
    SignalSpec("engine0_starter", "Engine 1 starter state", "/engines/engine[0]/starter", "bool", "bool"),
    SignalSpec("engine0_cranking", "Engine 1 cranking state", "/engines/engine[0]/cranking", "bool", "bool"),
    SignalSpec("engine0_prop_rpm", "Engine 1 propeller RPM", "/engines/engine[0]/thruster/rpm", "rpm", "rpm"),
    SignalSpec("engine0_prop_pitch", "Engine 1 propeller pitch", "/engines/engine[0]/thruster/pitch", "deg", "deg"),
    SignalSpec("engine0_prop_torque", "Engine 1 propeller torque", "/engines/engine[0]/thruster/torque", "ft-lb", "ft-lb"),
    SignalSpec("engine1_rpm", "Engine 2 RPM", "/engines/engine[1]/rpm", "rpm", "rpm"),
    SignalSpec("engine1_mp_inhg", "Engine 2 manifold pressure", "/engines/engine[1]/mp-inhg", "inHg", "inHg"),
    SignalSpec("engine1_fuel_flow_gph", "Engine 2 fuel flow", "/engines/engine[1]/fuel-flow-gph", "US gal/h", "US gal/h"),
    SignalSpec("engine1_oil_temp_degf", "Engine 2 oil temperature", "/engines/engine[1]/oil-temperature-degf", "°F", "°F"),
    SignalSpec("engine1_oil_pressure_psi", "Engine 2 oil pressure", "/engines/engine[1]/oil-pressure-psi", "psi", "psi"),
    SignalSpec("engine1_cht_degf", "Engine 2 cylinder head temperature", "/engines/engine[1]/cht-degf", "°F", "°F"),
    SignalSpec("engine1_egt_degf", "Engine 2 exhaust gas temperature", "/engines/engine[1]/egt-degf", "°F", "°F"),
    SignalSpec("engine1_n1", "Engine 2 N1", "/engines/engine[1]/n1", "%", "%"),
    SignalSpec("engine1_n2", "Engine 2 N2", "/engines/engine[1]/n2", "%", "%"),
    SignalSpec("engine1_running", "Engine 2 running state", "/engines/engine[1]/running", "bool", "bool"),
    SignalSpec("engine1_prop_rpm", "Engine 2 propeller RPM", "/engines/engine[1]/thruster/rpm", "rpm", "rpm"),
    SignalSpec("engine1_prop_torque", "Engine 2 propeller torque", "/engines/engine[1]/thruster/torque", "ft-lb", "ft-lb"),
    SignalSpec("fuel_total_gal_us", "Total usable fuel", "/consumables/fuel/total-gal_us", "US gal", "US gal"),
    SignalSpec("fuel_tank0_gal_us", "Fuel tank 1", "/consumables/fuel/tank[0]/level-gal_us", "US gal", "US gal"),
    SignalSpec("fuel_tank1_gal_us", "Fuel tank 2", "/consumables/fuel/tank[1]/level-gal_us", "US gal", "US gal"),
    # Common FlightGear electrical model conventions. Bus outputs report propagated current/state,
    # not a universal aircraft-specific voltage model.
    SignalSpec("electrical_battery_switch", "Battery master switch", "/controls/electric/battery-switch", "bool", "bool"),
    SignalSpec("electrical_generator0_switch", "Engine 1 generator switch", "/controls/electric/engine[0]/generator", "bool", "bool"),
    SignalSpec("electrical_avionics_switch", "Avionics master", "/controls/electric/avionics[0]", "bool", "bool"),
    SignalSpec("electrical_battery_supplier", "Battery supplier", "/systems/electrical/suppliers/battery[0]", "state", "state"),
    SignalSpec("electrical_alternator_supplier", "Alternator supplier", "/systems/electrical/suppliers/alternator[0]", "state", "state"),
    SignalSpec("electrical_bus_essential", "Essential bus output", "/systems/electrical/outputs/bus-essential", "state", "state"),
    SignalSpec("electrical_bus_avionics", "Avionics bus output", "/systems/electrical/outputs/avionics", "A/state", "A/state"),
    SignalSpec("electrical_starter_output", "Starter output", "/systems/electrical/outputs/starter[0]", "A/state", "A/state"),
    # FDLAS publishes its live detector values into /sim/fdlas/live. The companion
    # *_valid channels are required; a numeric zero alone is not evidence of a reading.
    SignalSpec("fdlas_normal_g", "FDLAS normal load", "/sim/fdlas/live/normal-g", "g", "g"),
    SignalSpec("fdlas_normal_g_valid", "FDLAS normal load valid", "/sim/fdlas/live/normal-g-valid", "bool", "bool"),
    SignalSpec("fdlas_longitudinal_g", "FDLAS longitudinal load", "/sim/fdlas/live/longitudinal-g", "g", "g"),
    SignalSpec("fdlas_longitudinal_g_valid", "FDLAS longitudinal load valid", "/sim/fdlas/live/longitudinal-g-valid", "bool", "bool"),
    SignalSpec("fdlas_lateral_g", "FDLAS lateral load", "/sim/fdlas/live/lateral-g", "g", "g"),
    SignalSpec("fdlas_lateral_g_valid", "FDLAS lateral load valid", "/sim/fdlas/live/lateral-g-valid", "bool", "bool"),
    SignalSpec("fdlas_roll_rate_dps", "FDLAS roll rate", "/sim/fdlas/live/roll-rate-dps", "deg/s", "deg/s"),
    SignalSpec("fdlas_pitch_rate_dps", "FDLAS pitch rate", "/sim/fdlas/live/pitch-rate-dps", "deg/s", "deg/s"),
    SignalSpec("fdlas_yaw_rate_dps", "FDLAS yaw rate", "/sim/fdlas/live/yaw-rate-dps", "deg/s", "deg/s"),
    SignalSpec("fdlas_roll_rate_valid", "FDLAS roll rate valid", "/sim/fdlas/live/roll-rate-dps-valid", "bool", "bool"),
    SignalSpec("fdlas_pitch_rate_valid", "FDLAS pitch rate valid", "/sim/fdlas/live/pitch-rate-dps-valid", "bool", "bool"),
    SignalSpec("fdlas_yaw_rate_valid", "FDLAS yaw rate valid", "/sim/fdlas/live/yaw-rate-dps-valid", "bool", "bool"),
    SignalSpec("fdlas_peak_normal_g", "FDLAS peak normal load", "/sim/fdlas/live/peak-normal-g", "g", "g"),
    SignalSpec("fdlas_peak_normal_g_valid", "FDLAS peak normal load valid", "/sim/fdlas/live/peak-normal-g-valid", "bool", "bool"),
    SignalSpec("fdlas_phase", "FDLAS flight phase", "/sim/fdlas/live/phase", "", "", value_type="string"),
    SignalSpec("fdlas_recording", "FDLAS recording", "/sim/fdlas/recording", "bool", "bool"),
    SignalSpec("fdlas_samples", "FDLAS recorded samples", "/sim/fdlas/samples", "samples", "samples"),
    SignalSpec("fdlas_landing_valid", "FDLAS last landing available", "/sim/fdlas/live/landing-valid", "bool", "bool"),
    SignalSpec("fdlas_landing_peak_g", "Last landing peak normal load", "/sim/fdlas/live/landing-peak-g", "g", "g"),
    SignalSpec("fdlas_landing_sink_fpm", "Last landing sink rate", "/sim/fdlas/live/landing-sink-fpm", "ft/min", "ft/min"),
    SignalSpec("fdlas_landing_bounces", "Last landing bounces", "/sim/fdlas/live/landing-bounces", "count", "count"),
    SignalSpec("fdlas_landing_touch_and_go", "Last landing touch-and-go", "/sim/fdlas/live/landing-touch-and-go", "bool", "bool"),
    SignalSpec("fdlas_takeoff_valid", "FDLAS last takeoff available", "/sim/fdlas/live/takeoff-valid", "bool", "bool"),
    SignalSpec("fdlas_takeoff_distance_ft", "Last takeoff roll distance", "/sim/fdlas/live/takeoff-distance-ft", "ft", "ft"),
    SignalSpec("fdlas_takeoff_liftoff_kt", "Last takeoff lift-off speed", "/sim/fdlas/live/takeoff-liftoff-kt", "kt", "kt"),
    # Radar state and weather source strings are read from the existing add-on namespace.
    SignalSpec("wxradar_mode", "Radar mode", "/instrumentation/mga-wxradar/mode", "", "", value_type="string"),
    SignalSpec("wxradar_range_nm", "Radar range", "/instrumentation/mga-wxradar/range-nm", "NM", "NM"),
    SignalSpec("wxradar_tilt_deg", "Radar tilt", "/instrumentation/mga-wxradar/tilt-deg", "deg", "deg"),
    SignalSpec("wxradar_gain_db", "Radar gain", "/instrumentation/mga-wxradar/gain-db", "dB", "dB"),
    SignalSpec("wxradar_source", "Radar source", "/instrumentation/mga-wxradar/source", "", "", value_type="string"),
    SignalSpec("wxradar_status", "Radar status", "/instrumentation/mga-wxradar/status", "", "", value_type="string"),
    SignalSpec("wxradar_live_regions", "Live radar weather regions", "/instrumentation/mga-wxradar/live-regions", "regions", "regions"),
    SignalSpec("wxradar_sweeps", "Radar sweeps", "/instrumentation/mga-wxradar/sweeps", "sweeps", "sweeps"),
    SignalSpec("wxradar_visible", "Radar window visible", "/instrumentation/mga-wxradar/visible", "bool", "bool"),
    SignalSpec("wxradar_bad_cells", "Invalid radar instructor cells", "/instrumentation/mga-wxradar/bad-cells", "cells", "cells"),
    SignalSpec("wxradar_weather_source", "Weather source", "/instrumentation/mga-wxradar/weather-source", "", "", value_type="string"),
    # FDLAS phase and radar source strings are preserved from FlightGear as strings.
)

OPTIONAL_TELEMETRY_KEYS = (
    "indicated_airspeed",
    "engine0_rpm",
    "engine0_mp_inhg",
    "engine0_fuel_flow_gph",
    "engine0_fuel_flow_pph",
    "engine0_oil_temp_degf",
    "engine0_oil_pressure_psi",
    "engine0_cht_degf",
    "engine0_egt_degf",
    "engine0_n1",
    "engine0_n2",
    "engine0_epr",
    "engine0_running",
    "engine0_starter",
    "engine0_cranking",
    "engine0_prop_rpm",
    "engine0_prop_pitch",
    "engine0_prop_torque",
    "engine1_rpm",
    "engine1_mp_inhg",
    "engine1_fuel_flow_gph",
    "engine1_oil_temp_degf",
    "engine1_oil_pressure_psi",
    "engine1_cht_degf",
    "engine1_egt_degf",
    "engine1_n1",
    "engine1_n2",
    "engine1_running",
    "engine1_prop_rpm",
    "engine1_prop_torque",
    "fuel_total_gal_us",
    "fuel_tank0_gal_us",
    "fuel_tank1_gal_us",
    "electrical_battery_switch",
    "electrical_generator0_switch",
    "electrical_avionics_switch",
    "electrical_battery_supplier",
    "electrical_alternator_supplier",
    "electrical_bus_essential",
    "electrical_bus_avionics",
    "electrical_starter_output",
    "fdlas_normal_g",
    "fdlas_normal_g_valid",
    "fdlas_longitudinal_g",
    "fdlas_longitudinal_g_valid",
    "fdlas_lateral_g",
    "fdlas_lateral_g_valid",
    "fdlas_roll_rate_dps",
    "fdlas_pitch_rate_dps",
    "fdlas_yaw_rate_dps",
    "fdlas_roll_rate_valid",
    "fdlas_pitch_rate_valid",
    "fdlas_yaw_rate_valid",
    "fdlas_peak_normal_g",
    "fdlas_peak_normal_g_valid",
    "fdlas_phase",
    "fdlas_recording",
    "fdlas_samples",
    "fdlas_landing_valid",
    "fdlas_landing_peak_g",
    "fdlas_landing_sink_fpm",
    "fdlas_landing_bounces",
    "fdlas_landing_touch_and_go",
    "fdlas_takeoff_valid",
    "fdlas_takeoff_distance_ft",
    "fdlas_takeoff_liftoff_kt",
    "wxradar_mode",
    "wxradar_range_nm",
    "wxradar_tilt_deg",
    "wxradar_gain_db",
    "wxradar_source",
    "wxradar_status",
    "wxradar_live_regions",
    "wxradar_sweeps",
    "wxradar_visible",
    "wxradar_bad_cells",
    "wxradar_weather_source",
)
DEFAULT_TELEMETRY_KEYS = tuple(
    spec.key for spec in FLIGHTGEAR_SIGNAL_SPECS
    if spec.key not in OPTIONAL_TELEMETRY_KEYS
)


def flightgear_protocol_type_and_format(value_type: str) -> tuple[str, str]:
    """Return a documented FlightGear generic-protocol type and ASCII format."""
    if value_type == "string":
        return "string", "%s"
    if value_type == "float":
        return "float", "%.6f"
    raise ValueError(f"Unsupported FlightGear protocol value type: {value_type!r}")


class FlightGearAvionicsAdapter:
    """Normalize existing FlightGear generic-protocol values into shared state.

    `received_at` and `now` use the same monotonic clock. Supplying both enables
    stale-data detection without depending on wall-clock time or Qt.
    """

    def __init__(
        self,
        specs: tuple[SignalSpec, ...] = FLIGHTGEAR_SIGNAL_SPECS,
        stale_after: float = 3.0,
    ):
        if stale_after <= 0:
            raise ValueError("stale_after must be positive")
        keys = [spec.key for spec in specs]
        paths = [spec.property_path for spec in specs]
        if len(keys) != len(set(keys)):
            raise ValueError("Signal keys must be unique")
        if len(paths) != len(set(paths)):
            raise ValueError("Signal property paths must be unique")
        if any(spec.value_type not in {"float", "string"} for spec in specs):
            raise ValueError("Signal value_type must be double or string")
        self.specs = specs
        self.stale_after = float(stale_after)

    @staticmethod
    def _number(value: object) -> float | None:
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            return None
        number = float(value)
        return number if math.isfinite(number) else None

    def adapt(
        self,
        properties: Mapping[str, object],
        *,
        received_at: float | None = None,
        now: float | None = None,
    ) -> AvionicsSnapshot:
        """Convert exact property-path values; missing/bad values stay explicit."""
        if not isinstance(properties, Mapping):
            raise TypeError("properties must be a mapping of exact FlightGear property paths")
        if (received_at is None) != (now is None):
            raise ValueError("received_at and now must be supplied together")
        age = None
        stale = False
        if received_at is not None and now is not None:
            try:
                received = float(received_at)
                current = float(now)
            except (TypeError, ValueError) as exc:
                raise ValueError("timestamps must be finite monotonic seconds") from exc
            if not math.isfinite(received) or not math.isfinite(current):
                raise ValueError("timestamps must be finite monotonic seconds")
            age = max(0.0, current - received)
            stale = age > self.stale_after

        values: dict[str, AvionicsValue] = {}
        for spec in self.specs:
            raw = properties.get(spec.property_path)
            raw_number: float | str | None
            normalized: float | str | None
            if raw is None or (spec.value_type == "string" and raw == ""):
                quality = SignalQuality.UNAVAILABLE
                raw_number = normalized = None
            elif spec.value_type == "string":
                if not isinstance(raw, str):
                    quality = SignalQuality.INVALID
                    raw_number = normalized = None
                else:
                    raw_number = normalized = raw.strip()
                    quality = SignalQuality.VALID if normalized else SignalQuality.UNAVAILABLE
            else:
                raw_number = self._number(raw)
                if raw_number is None:
                    quality = SignalQuality.INVALID
                    normalized = None
                else:
                    normalized = raw_number * spec.scale
                    if not math.isfinite(normalized):
                        normalized = None
                        quality = SignalQuality.INVALID
                    else:
                        if spec.wrap is not None:
                            normalized %= spec.wrap
                        quality = SignalQuality.VALID
            if stale and quality is SignalQuality.VALID:
                quality = SignalQuality.STALE
            values[spec.key] = AvionicsValue(
                key=spec.key,
                label=spec.label,
                value=normalized,
                unit=spec.unit,
                quality=quality,
                source="FlightGear",
                property_path=spec.property_path,
                raw_value=raw_number,
            )
        return AvionicsSnapshot(source="FlightGear", values=values, age_seconds=age)


# Exact, quality-gated source bindings for the local G1000 PFD trainer.
# Selected bugs, slip, CDI/nav state and TAS remain trainer-owned because the
# current FlightGear feed does not provide verified sources for those fields.
G5_LIVE_BINDINGS: tuple[tuple[str, str], ...] = (
    ("pitch", "pitch"),
    ("roll", "roll"),
    ("airspeed", "indicated_airspeed"),
    ("altitude", "indicated_altitude"),
    ("heading", "indicated_heading"),
    ("groundspeed", "groundspeed"),
    ("baro", "altimeter_setting"),
)


G1000_PFD_LIVE_BINDINGS: tuple[tuple[str, str], ...] = (
    ("pitch", "pitch"),
    ("roll", "roll"),
    ("airspeed", "indicated_airspeed"),
    ("altitude", "indicated_altitude"),
    ("vsi", "vertical_speed"),
    ("heading", "indicated_heading"),
    ("baro", "altimeter_setting"),
    ("groundspeed", "groundspeed"),
)


def parse_generic_protocol_packet(
    raw_packet: str,
    field_paths: tuple[str, ...] | list[str],
    *,
    required_fields: int,
    string_fields: tuple[str, ...] | list[str] = (),
) -> dict[str, float | str | None]:
    """Parse tab/comma-delimited FlightGear telemetry using explicit string fields.

    Optional appended fields allow older saved 17-channel protocol files to
    remain usable after new channels are added. Missing optional tail fields
    become None; malformed, blank and non-finite numeric values are not forwarded.
    """
    if not isinstance(raw_packet, str):
        raise TypeError("raw_packet must be text")
    paths = tuple(field_paths)
    if not paths or len(paths) != len(set(paths)):
        raise ValueError("field_paths must be non-empty and unique")
    if isinstance(required_fields, bool) or not isinstance(required_fields, int):
        raise TypeError("required_fields must be an integer")
    if required_fields < 1 or required_fields > len(paths):
        raise ValueError("required_fields must be within the field path count")
    string_paths = set(string_fields)
    if not string_paths.issubset(set(paths)):
        raise ValueError("string_fields must be included in field_paths")

    parts = raw_packet.rstrip("\r\n").split("\t")
    if len(parts) < required_fields and "," in raw_packet:
        parts = raw_packet.strip().split(",")
    if len(parts) < required_fields:
        raise ValueError(
            f"short telemetry packet: {len(parts)}/{required_fields} required fields"
        )
    parts = parts[:len(paths)]
    parts.extend([""] * (len(paths) - len(parts)))

    parsed: dict[str, float | str | None] = {}
    for path, raw in zip(paths, parts):
        token = raw.strip()
        if not token:
            parsed[path] = None
            continue
        if path in string_paths:
            parsed[path] = token
            continue
        try:
            value = float(token)
        except (TypeError, ValueError):
            parsed[path] = None
            continue
        parsed[path] = value if math.isfinite(value) else None
    return parsed


def _merge_live_snapshot(
    snapshot: Mapping[str, object],
    base_state: Mapping[str, object],
    bindings: tuple[tuple[str, str], ...],
) -> tuple[dict[str, object], list[str], list[str]]:
    """Merge only valid source indications; preserve every unsourced trainer field."""
    if not isinstance(snapshot, Mapping) or not isinstance(base_state, Mapping):
        raise TypeError("snapshot and base_state must be mappings")
    samples = snapshot.get("values", {})
    if not isinstance(samples, Mapping):
        samples = {}

    merged = dict(base_state)
    applied: list[str] = []
    skipped: list[str] = []
    for target, source_key in bindings:
        sample = samples.get(source_key)
        if not isinstance(sample, Mapping) or sample.get("quality") != SignalQuality.VALID.value:
            skipped.append(source_key)
            continue
        value = FlightGearAvionicsAdapter._number(sample.get("value"))
        if value is None:
            skipped.append(source_key)
            continue
        merged[target] = value
        applied.append(target)
    return merged, applied, skipped


def merge_g1000_pfd_live_snapshot(
    snapshot: Mapping[str, object],
    base_state: Mapping[str, object],
) -> tuple[dict[str, object], list[str], list[str]]:
    """Merge the supported live indication set into the G1000 PFD trainer."""
    return _merge_live_snapshot(snapshot, base_state, G1000_PFD_LIVE_BINDINGS)


def merge_g5_live_snapshot(
    snapshot: Mapping[str, object],
    base_state: Mapping[str, object],
) -> tuple[dict[str, object], list[str], list[str]]:
    """Merge the supported live indication set into the G5 trainer."""
    return _merge_live_snapshot(snapshot, base_state, G5_LIVE_BINDINGS)
