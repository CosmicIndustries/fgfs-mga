# Avionics reference: G1000 NXi, Black Square, and Sky4Sim

**Scope:** FlightGear/MGA fleet project in `CosmicIndustries/fgfs-mga`. This note separates reusable FlightGear work from Microsoft Flight Simulator (MSFS)-only products and code.

## Findings

### 1. Existing FlightGear implementation

The current PA-28 glass-panel work uses FlightGear's native **FG1000** implementation as a display engine. It is not a native Garmin G1000 NXi.

Relevant project files:

- `aircraft/fleet-round/built/PA28/Models/Cosmic-G500/g1000.xml` — Archer GDU 1040 PFD bezel/model, scaled to 85%.
- `aircraft/fleet-round/built/PA28/Models/Cosmic-G500/g1000-t.xml` — Archer trainer PFD bezel/model, scaled to 78%.
- `aircraft/fleet-round/built/PA28/Models/Cosmic-G500/g500.xml` — G500 stand-in using the FG1000 display model.
- `aircraft/fleet-round/built/PA28/Models/Cosmic-G500/glass.nas` — creates 1024x768 canvases with mipmapping; loads FG1000 and GenericInterfaceController; attaches PFD device 1 and optional MFD device 2; contains the G5 paused-update workaround and Archer transponder automation.
- `aircraft/fleet-round/tools/round3/g1000_view_test.sh` — visual/runtime inspection harness for the Archer display and canvas textures.
- `aircraft/fleet-round/README.md` — round-3 panel history and known fidelity limitations.

The Arrow and Seminole G500 are currently a single FG1000 PFD display stand-in; their engine instruments remain separate panel gauges. The Archer gets PFD + MFD, and the trainer adds a compact mechanical six-pack.

### 2. FlightGear's native FG1000 source and integration guidance

The FlightGear FG1000 is already a Canvas/Nasal avionics system. Its existing architecture includes MFD page groups, controllers, map layers, softkeys, and an Emesary messaging boundary between the avionics and simulator state. The generic interface adapts route manager, GPS, navigation, NAV/COM and single-piston-engine data. Multi-engine aircraft need an aircraft-specific EIS publisher/interface adapter.

Reference:
- [FlightGear FG1000 architecture and integration notes](https://wiki.flightgear.org/FG1000)
- [FlightGear G1000 configuration guide](https://wiki.flightgear.org/G1000)

**Integration-order item to test:** the project currently calls `GenericInterfaceController.start()` before it creates the `FG1000` instance. FlightGear's guide says to instantiate/start the FG1000 first and start the interface afterward, because the interface publishes data the display needs during initialization. Do not reorder blindly: capture current property/log output, change order on a test branch, then compare PFD/MFD data and startup behavior.

### 3. Microsoft G1000 NXi source mirror: reference only

Microsoft's [MSFS avionics source mirror](https://github.com/microsoft/msfs-avionics-mirror) contains the Working Title G1000 NXi implementation. Relevant source areas include:

- `src/workingtitle-instruments-g1000/html_ui/PFD/`
- `src/workingtitle-instruments-g1000/html_ui/MFD/`
- `src/workingtitle-instruments-g1000/html_ui/Common/`
- `src/garminsdk/` — shared Garmin avionics logic
- `src/sdk/` — MSFS avionics framework

**Critical licensing boundary:** the mirror's LICENSE includes an addendum that restricts the source and derivative works to use in Microsoft Flight Simulator. It must not be copied, ported, or compiled into FlightGear. Use the source only to understand high-level feature behavior and screen organization. Implement the FlightGear equivalent using FlightGear's own FG1000/Canvas/Nasal systems or independently authored code.

Reference: [Microsoft mirror LICENSE](https://github.com/microsoft/msfs-avionics-mirror/blob/main/LICENSE).

### 4. Black Square and TDS GTNXi are a separate MSFS integration path

TDS documents virtual-cockpit integration for MSFS add-on aircraft and lists **Black Square Commander 114** among supported aircraft. The Black Square Turbine Duke manual also documents selecting TDS GTN Xi 750/650 avionics through its tablet options. These are GTN Xi GPS integrations, not a G1000 NXi PFD/MFD replacement.

References:
- [TDS GTNXi virtual-cockpit compatibility](https://tdssim.com/gtnxivcintegration)
- [Black Square Turbine Duke manual](https://downloads.justflight.com/products/JFF003870/BKSQ_TurbineDukeManual.pdf)

Treat the Black Square/TDS path as MSFS-specific and independent from the FlightGear build. Do not assume the TDS integration SDK, aircraft modules, or GTNXi package can be loaded by FlightGear.

### 5. Sky4Sim is an MSFS EFB reference, not a FlightGear plug-in

Sky4Sim Pad NG is an in-simulator MSFS electronic flight bag. Its published feature set includes airport and navaid information, map filters, flight planning and navigation logs, simulator/live weather, PDF documents/charts, a pilot book/flight log, and flight-plan exchange with aircraft avionics. The documentation exposes an internal Sky4Sim server and SimConnect connection status. The FAQ explicitly says it is MSFS-exclusive and not compatible with X-Plane or DCS.

References:
- [Sky4Sim product overview](https://sky4sim.com/)
- [Sky4Sim Pad NG feature list](https://sky4sim.com/sky4sim-pad-free/)
- [Sky4Sim NG documentation](https://sky4sim.com/sky4sim-ng-documentation/)
- [Sky4Sim FAQ / compatibility](https://sky4sim.com/faq/)

Do not try to install Sky4Sim into FlightGear. Use it as a UX/functionality reference for a separately implemented **Cosmic EFB** in the FlightGear project.

## Recommended FlightGear implementation sequence

1. **Stabilize existing FG1000 integration.** Verify startup ordering, PFD/MFD data population, canvas mipmapping, paused startup, reset behavior, and avionics power gating.
2. **Build an aircraft-specific data adapter.** Archer: engine/fuel/airdata and G1000 configuration. Seminole: dual-engine EIS publisher and independent engine values. Keep simulator system properties as the source of truth.
3. **Increase native FG1000 feature coverage.** Prioritize flight-plan page and edits, nearest airports/VOR/NDB, procedure/approach selection where supported by FlightGear navdata, map layers, timers, and checklists. Label any simulated/estimated behavior clearly.
4. **Build a separate Cosmic EFB.** Qt Quick/QML interface with a map, airport details, frequencies, route sheet, METAR/TAF, PDF/checklist viewer, and flight log. Connect to FlightGear through a documented local property-tree interface; keep EFB state separate from flight-model state.
5. **Keep NXi/GTNXi fidelity claims honest.** The project can provide an NXi-inspired training interface, but should not be described as a certified or fully accurate Garmin NXi simulation without feature-by-feature validation.

## Validation gates

- PFD and MFD start reliably on cold start, reload, reset, and paused launch.
- No silent fallback where a required data source is absent; expose a status property and log the missing adapter.
- Engine indications are independently driven for each engine on the Seminole.
- Flight-plan edits round-trip between the EFB and FlightGear route manager without duplicate or stale waypoints.
- METAR/TAF timestamps and source are visible; real-world weather is not silently substituted for simulator weather.
- Every feature is classified as native simulator data, derived value, static reference data, or training-only approximation.
