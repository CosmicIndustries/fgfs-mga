# Weather-radar training reference

## Scope

radar.py contains a deterministic synthetic beam/range-gate solver.
flightgear_adapter.py maps a FlightGear position/orientation snapshot and an
instructor-authored geographic scenario into the solver's local ENU frame.

This is a **synthetic training path**, not a live weather feed, certified
weather radar, or calibrated radar equation. FlightGear's scalar
/environment/rain-norm and /environment/snow-norm values are deliberately
not interpreted as dBZ or converted into spatial echoes.

## Scenario contract

A scenario is a UTF-8 JSON object with schema version 1:

```json
{
  "schema_version": 1,
  "source": "synthetic",
  "scenario_id": "training-line-01",
  "created_at_utc": "2026-12-13T00:00:00Z",
  "description": "Instructor-authored eastbound practice cell",
  "cells": [
    {
      "cell_id": "cell-east-01",
      "latitude_deg": 0.0,
      "longitude_deg": 0.045,
      "radius_m": 500.0,
      "base_altitude_m": 500.0,
      "top_altitude_m": 2500.0,
      "reflectivity_dbz": 42.0,
      "attenuation_db_per_km": 4.0,
      "hydrometeor": "rain"
    }
  ]
}
```

Cell latitude/longitude are WGS-84. Base/top are metres MSL. Radius is a
horizontal ground-plane radius; the reference solver treats each cell as a
vertical cylinder. reflectivity_dbz is an instructor-assigned synthetic
value, not an observation. source must be exactly synthetic; unknown fields
are rejected so an environmental scalar cannot silently become radar truth.
A zero-cell scenario represents a known-clear training volume.

## FlightGear state and property transport

The adapter accepts a mapping containing one sample of these four properties:

- /position/latitude-deg
- /position/longitude-deg
- /position/altitude-ft (converted to metres MSL)
- /orientation/heading-deg (true heading)

For a static or independently captured sample, pass the mapping to
FlightGearState.from_properties(). For a live low-rate sample, use the
optional FlightGearTelnetClient below. It queries the four properties
sequentially and reports the read duration; the values are not guaranteed to
come from the exact same simulator frame. WGS-84 ECEF-to-ENU conversion
handles antimeridian wrapping and localizes cells relative to the aircraft.

## Example

```python
from flightgear_adapter import (
    FlightGearState, load_synthetic_scenario, prepare_scan_inputs
)
from radar import scan_azimuth

scenario = load_synthetic_scenario("training-line-01.json")
aircraft = FlightGearState.from_properties(property_snapshot)
cells, config = prepare_scan_inputs(
    scenario, aircraft, azimuth_offset_deg=0, tilt_deg=0,
    max_range_m=40000, gate_size_m=500,
)
gates = scan_azimuth(cells, config)

# Keep scenario.scenario_id, source and created_at_utc with the rendered frame.
# Display the mode as SYNTHETIC; never label these returns as live weather.
```

## Validation

Run from this directory:

```bash
python3 test_radar.py
python3 test_flightgear_adapter.py
python3 test_flightgear_telnet.py
```

Tests cover WGS-84 local axes, antimeridian wrapping, feet-to-metres
conversion, strict scenario provenance, invalid fields, an end-to-end
synthetic cell scan, and the read-only Telnet allowlist/loopback handshake.

## Not implemented

There is no FlightGear plugin/Nasal bridge, continuous telemetry stream,
high-rate property transport, live weather-volume ingestion, real-world
reflectivity source, radar display renderer, terrain/clutter model, Doppler
processing, antenna stabilization, calibrated attenuation, or operational
weather depiction. The Telnet client is a low-rate four-property snapshot
reader only; the adapter prepares synthetic scan inputs for the standalone
Python reference solver and does not produce a cockpit display.


## Optional live property-tree read path

FlightGear's built-in telnet server can expose its property tree to a local
TCP client. Start the simulator with:

```bash
fgfs --telnet=5501
```

The Python client defaults to 127.0.0.1:5501 and reads only the four
position/orientation properties used by the synthetic adapter. It does not
send property writes, Nasal commands, or arbitrary command strings:

```python
from flightgear_telnet import FlightGearTelnetClient
from flightgear_adapter import load_synthetic_scenario, prepare_scan_inputs
from radar import scan_azimuth

scenario = load_synthetic_scenario("training-line-01.json")
with FlightGearTelnetClient() as fg:
    snapshot = fg.read_snapshot(max_capture_duration_seconds=2.0)

cells, config = prepare_scan_inputs(scenario, snapshot.state, tilt_deg=0)
gates = scan_azimuth(cells, config)
```

The client reports how long its four sequential property reads took. They are
not guaranteed to represent the exact same simulator frame. Reject captures
that exceed the application's allowed skew. The telnet protocol is a low-rate
control/inspection path (commonly around 5 commands per second by default),
not a high-rate flight-dynamics transport. Keep scan refresh slower than the
actual snapshot rate. Use FlightGear's generic/binary network protocols for
higher-rate telemetry rather than increasing the radar loop's polling load.

**Security:** FlightGear's telnet service can read and modify the property tree
and invoke built-in commands. Keep it on loopback; do not expose this port to
the LAN or internet. The Python wrapper is read-only, but the FlightGear server
itself is not. Remote hosts are rejected unless the caller explicitly opts in.

References:
- FlightGear manual, network options: https://flightgear.gitlab.io/getstart/release-2024.1/en/getstart-en.pdf
- FlightGear Telnet usage: https://wiki.flightgear.org/Telnet_usage
- FlightGear property protocol source (pinned 2024.1.7 commit):
  https://github.com/FlightGear/flightgear/blob/7241807173248abd838e2ab11337fbc5b2ae20b0/src/Network/propsProtocol.cxx
