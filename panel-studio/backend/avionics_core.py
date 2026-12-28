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


@dataclass(frozen=True)
class AvionicsValue:
    """One value with its source and quality; missing data is never fabricated."""

    key: str
    label: str
    value: float | None
    unit: str
    quality: SignalQuality
    source: str
    property_path: str
    raw_value: float | None = None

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
        return item.value

    def to_dict(self) -> dict:
        return {
            "schema_version": "1.0",
            "source": self.source,
            "age_seconds": self.age_seconds,
            "values": {key: item.to_dict() for key, item in self.values.items()},
        }


# These paths deliberately mirror the read-only channels already exported by
# Panel Studio's FlightGearTelemetry. Do not relabel generic airspeed as IAS or
# position altitude as indicated altitude: those are separate indications.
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
)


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
            if raw is None:
                quality = SignalQuality.UNAVAILABLE
                raw_number = normalized = None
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
) -> dict[str, float | None]:
    """Parse tab/comma-delimited numeric FlightGear telemetry.

    Optional appended fields allow older saved 17-channel protocol files to
    remain usable after new channels are added. Missing optional tail fields
    become None; malformed, blank and non-finite values are not forwarded.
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

    parts = raw_packet.rstrip("\r\n").split("\t")
    if len(parts) < required_fields and "," in raw_packet:
        parts = raw_packet.strip().split(",")
    if len(parts) < required_fields:
        raise ValueError(
            f"short telemetry packet: {len(parts)}/{required_fields} required fields"
        )
    parts = parts[:len(paths)]
    parts.extend([""] * (len(paths) - len(parts)))

    parsed: dict[str, float | None] = {}
    for path, raw in zip(paths, parts):
        token = raw.strip()
        if not token:
            parsed[path] = None
            continue
        try:
            value = float(token)
        except (TypeError, ValueError):
            parsed[path] = None
            continue
        parsed[path] = value if math.isfinite(value) else None
    return parsed


def merge_g1000_pfd_live_snapshot(
    snapshot: Mapping[str, object],
    base_state: Mapping[str, object],
) -> tuple[dict[str, object], list[str], list[str]]:
    """Copy valid live indications into a local trainer state without inference.

    Unavailable, invalid or stale indications leave the existing trainer value
    untouched. Returns the merged copy, imported display fields and skipped
    source signal keys so the UI can disclose exactly what was imported.
    """
    if not isinstance(snapshot, Mapping) or not isinstance(base_state, Mapping):
        raise TypeError("snapshot and base_state must be mappings")
    samples = snapshot.get("values", {})
    if not isinstance(samples, Mapping):
        samples = {}

    merged = dict(base_state)
    applied: list[str] = []
    skipped: list[str] = []
    for target, source_key in G1000_PFD_LIVE_BINDINGS:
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


def merge_g5_live_snapshot(
    snapshot: Mapping[str, object],
    base_state: Mapping[str, object],
) -> tuple[dict[str, object], list[str], list[str]]:
    """Copy verified live indications into the local G5 trainer state."""
    if not isinstance(snapshot, Mapping) or not isinstance(base_state, Mapping):
        raise TypeError("snapshot and base_state must be mappings")
    samples = snapshot.get("values", {})
    if not isinstance(samples, Mapping):
        samples = {}

    merged = dict(base_state)
    applied: list[str] = []
    skipped: list[str] = []
    for target, source_key in G5_LIVE_BINDINGS:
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
