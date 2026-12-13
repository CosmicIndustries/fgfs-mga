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
python3 test_render_ppi.py
python3 test_run_training_ppi.py
```

Tests cover WGS-84 local axes, antimeridian wrapping, feet-to-metres
conversion, strict scenario provenance, invalid fields, an end-to-end
synthetic cell scan, the read-only Telnet allowlist/loopback handshake, PPI
sector geometry, safe SVG escaping, and the one-shot runner pipeline.

## Synthetic PPI display and one-shot runner

`render_ppi.py` converts a completed azimuth sweep into a self-contained
scalable SVG. It draws range gates, relative azimuth sectors, range rings and
the aircraft nose marker. The frame always carries a visible
**SYNTHETIC TRAINING ONLY** label, the scenario identifier/timestamp, heading,
altitude and a clearly illustrative (not manufacturer-calibrated) category
palette.

To generate a one-shot PPI from a live FlightGear position/orientation
snapshot and an instructor-authored scenario:

1. Start FlightGear with its property server enabled:

   ```bash
   fgfs --telnet=5501
   ```

   **Network security caveat:** in the pinned FlightGear 2024.1.7 source,
   `FGProps::open()` calls `simgear::NetChannel::bind("", port)`; it does not
   explicitly bind the listener to 127.0.0.1. Treat this as a potentially
   wildcard-bound, unauthenticated property/command service. The Python
   client's loopback destination does **not** constrain the server's listening
   interfaces. Before enabling it, inspect the listener with:

   ```bash
   ss -ltnp 'sport = :5501'
   ```

   Configure the host firewall to block inbound TCP/5501 on every non-loopback
   interface. Do not enable this listener on a network-exposed machine without
   that firewall restriction. FlightGear's Telnet service accepts property
   writes and built-in commands; the client in this package sends only
   allowlisted `get` requests.

2. Create a JSON scenario using the contract above and position its cells
   around the simulated aircraft's route.
3. Run from this directory:

   ```bash
   python3 run_training_ppi.py training-line-01.json \
     --port 5501 --range-km 40 --tilt-deg 0 \
     --azimuth-step-deg 5 --output /tmp/weather-radar-training.svg
   ```

The runner reads the four allowlisted aircraft properties once, measures
capture duration, computes a deterministic synthetic 360-degree sweep, and
writes the SVG. Re-run manually to refresh it; this is not a continuous
cockpit instrument or an automatic FlightGear display. Firewall-restrict the
server to loopback access; the pinned Telnet server does not explicitly bind
to the loopback interface. The SVG can be opened in a browser or inspected by
a panel renderer as a scalable source asset.

## Not implemented

There is no FlightGear plugin/Nasal bridge, continuous telemetry stream,
high-rate property transport, live weather-volume ingestion, real-world
reflectivity source, in-simulator radar controller or cockpit display renderer,
terrain/clutter model, Doppler processing, antenna stabilization, calibrated
attenuation, or operational weather depiction. The Telnet client is a low-rate
four-property snapshot reader only; the renderer consumes the standalone
synthetic solver's output and does not represent observed weather.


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

**Security:** the Python client connects to literal loopback by default and
rejects remote hosts unless explicitly opted in. That setting affects only the
client destination; it does not make FlightGear's listener loopback-only. The
pinned FlightGear server calls `bind("", port)`, so use a host firewall to
block non-loopback inbound access. The server itself accepts property writes
and built-in commands even though this wrapper sends only four allowlisted
`get` requests. Never expose this unauthenticated service to the LAN or internet.

References:
- FlightGear manual, network options: https://flightgear.gitlab.io/getstart/release-2024.1/en/getstart-en.pdf
- FlightGear Telnet usage: https://wiki.flightgear.org/Telnet_usage
- FlightGear property protocol source (pinned 2024.1.7 commit):
  https://github.com/FlightGear/flightgear/blob/7241807173248abd838e2ab11337fbc5b2ae20b0/src/Network/propsProtocol.cxx
