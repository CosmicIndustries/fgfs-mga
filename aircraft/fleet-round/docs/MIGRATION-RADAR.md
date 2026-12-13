# Cosmic Industries / FlightGear Migration Radar

**Project:** CosmicIndustries/fgfs-mga  
**Audit branch:** audit/fix-carrier-demo-ci  
**Primary runtime target:** ROCK 5B+, FlightGear 2024.1.7  
**Last consolidated update:** 2026-12-13

This is the cross-workstream index for the ongoing FlightGear audit, avionics, fleet, board reliability, and wildlife work. Keep it updated whenever a major implementation, migration, test gate, or newly discovered blocker changes state.

## Status legend

- **GREEN — source/CI gate passed:** repository/static/automated checks passed. This does not imply simulator, board, or hardware validation.
- **AMBER — in progress:** design, code, or source-level fix exists; integration or relevant verification remains.
- **RED — confirmed blocker/regression:** a specific failure needs resolution before the track can advance.
- **GREY — research/backlog:** scoped and documented, but implementation has not begun.

## Current radar

| Workstream | Status | What is now in the branch | Next gate / dependency |
|---|---|---|---|
| FlightGear 2024.1.7 + SimGear patch stack | **AMBER** | Upstream pins documented; launcher and sound patches audited; launcher network requests now have timeouts and streaming body caps; map tiles validate image data and check atomic cache writes; unified-diff hunk integrity validator added. | Apply both patches cleanly to the pinned source trees; build FlightGear/SimGear for the ROCK board; verify network behavior on Qt version shipped there; run runtime regression and sound tests. |
| Launcher, QML, preflight and map | **GREEN / AMBER** | Latest confirmed green CI includes generated installer consistency, shell syntax, launcher/control/FFB/Qt checks. METAR, satellite and map-tile transfers were changed from progress-only limits to incremental readyRead draining into capped buffers. | Re-run CI after the latest streaming-cap patch; compile Qt/C++; test timeout, redirect, bad image, oversize response, stale cache and cancellation on board. |
| Board test/install safety | **GREEN / AMBER** | Shared flock/noclobber mismatch addressed with exact owner tokens; runtime test wrappers and aircraft installers now coordinate a shared lock; child/batch helpers pass the exact token; CI static check rejects global pkill fgfs and checks lock lifecycle. | Run the complete test queue on ROCK 5B+; test SIGINT/SIGTERM and power interruption; verify restore paths for Nasal/autosave; inspect lock cleanup after forced termination. |
| Next-gen JSBSim fleet | **AMBER** | Eleven standalone aircraft FDM test logs exist; trim-failure false-green path fixed in audit branch; README distinguishes standalone JSBSim tests from selected FG runs and documents electric/scramjet approximations. | Rerun all historical tests after criteria changes; expand acceptance bands for top-speed/takeoff; validate FDM parameters against credible aircraft data; complete missing full FlightGear envelope matrix. |
| Existing MGA fleet (Archer, Arrow, Seminole, Decathlon, Citabria, AT series) | **AMBER** | Existing JSBSim/YASim aircraft and cockpit packages audited. Archer/Arrow/Seminole POH deltas and ground-roll differences are documented; several aircraft were started in FG, not all fully flown against book performance. | Re-run full fleet round on the board, including climb/cruise/stall/approach/landing, engine-out and failure cases; investigate PA-28 ground-roll excess and FG crash/core reports. |
| G1000 / FG1000 / Archer EIS | **AMBER** | Existing panel confirmed as native FG1000-based, not true NXi. PA-28-specific publisher adds the missing CHTDegF mapping; source and built copies are checked in CI; installer copy lists updated. | Validate live CHT against JSBSim in FlightGear; trace all EIS data, power gating and startup/reload behavior; review interface startup order and EIS controller defaults. |
| Seminole dual-engine EIS | **GREY** | The stock FG1000 generic publisher and EIS controller are single-engine. The current Seminole remains PFD-only/G500 stand-in; this limitation is documented. | Design a two-engine publisher plus a controller/page that consumes separate left/right engine records; verify each value independently before enabling MFD. |
| G1000 NXi / Black Square / TDS / Sky4Sim references | **GREY** | MSFS-specific sources and integrations identified; source/license boundaries documented. Sky4Sim is treated as an EFB UX reference, not a FlightGear plug-in. | Implement FlightGear-native EFB and avionics features; do not port MSFS-restricted source or rely on SimConnect/TDS SDK. |
| Garmin AXIS / G2000 PRIME / G3000 PRIME | **GREY** | Garmin product families separated into different aircraft/UX capability profiles; AXIS onboard weather-radar limitation documented. | Translate modular display, synoptic, smart checklist, window management and route-what-if concepts into Panel Studio configuration profiles. |
| Cloud immersion / weather radar | **AMBER** | CloudSurf/A339X reviewed with portability/license boundaries; native FG WX/RDR-160/Primus display assets, thunderstorm-object WXR layer and RainViewer tile overlay catalogued; radar2 confirmed tactical/RWR. A synthetic beam/range/attenuation solver, WGS-84-to-ENU scenario adapter and loopback-only read-only FlightGear Telnet snapshot client now exist. The client reads only position/orientation properties and measures sequential-read duration; an end-to-end synthetic scan test joins the client, adapter and solver. No scalar rain/snow-to-dBZ conversion is used. | Validate the property client against a live FlightGear instance on ROCK 5B+ and measure actual snapshot skew; build a higher-rate/typed telemetry path only if needed; then implement the radar controller/display renderer and validate scenario truth. Separately runtime-test legacy WXR assets and prototype independent OSG cloud immersion with strict particle/frame budgets. No live weather feed or cockpit radar display is implemented. |
| Wildlife fleet — ambient + flyable birds/insects | **AMBER** | Requirements and architecture documented: ambient force-based agents; flyable species use six-DOF JSBSim. UFO/teleport movement explicitly excluded. Starter species and flock/foraging behaviors scoped. | Implement and verify a first flyable house sparrow and dragonfly FDM; collect sourced biomechanics values; prototype ambient reduced-order flight manager and LOD on ROCK 5B+. |
| Wildlife game theory | **GREEN / AMBER** | Python primitives for vigilance volunteer's dilemma, Hawk-Dove contest, foraging expected utility, seeded softmax action choice, pursuit/evasion risk; unit tests run in CI. | Calibrate payoff functions with species/ecology references; connect behavior selection to live agent goals without overriding flight dynamics. |
| Wildlife collision / impact physics | **AMBER** | Standalone swept-sphere time-of-impact and translational point-impact solver with restitution, Coulomb friction, momentum conservation, energy loss and average force; unit tests added. | Confirm latest CI; add contact-point rotational impulses, mesh/component collision, species injury and aircraft-specific damage adapters; model propeller strike and engine ingestion separately; runtime test. |
| Audio DSP / watchdog | **AMBER** | CamillaDSP direction standardized; watchdog can detect/recover certain stuck states in a fake ALSA test harness. Physical HDMI freeze cause and real-device recovery remain unknown. | Reproduce on board with kernel/PipeWire logs; verify ALSA pointer behavior, recovery and surround routing on the actual HDMI device. |
| Saitek Cyborg Evo Force / FFB driver | **AMBER** | Temporary driver loader and installer/rollback checks exist; no permanent boot changes are intended by the temporary test path. | Compile/load against the actual ROCK kernel, verify HID binding and real force output at minimum gain, then test disconnect/reconnect and unload rollback. |
| Panel Studio / Flight Asset Foundry / Panel Trainer | **AMBER** | Prior design requirements captured: design-first QML, 2D/3D panel transforms, SVG instruments, lazy thumbnails, aircraft catalog and interactive system training. | Reconcile current working tree and build state; verify every aircraft panel loads; add transform persistence and live property-bound instrument previews. |
| Multi-monitor FlightGear startup | **AMBER** | Startup requirements recorded: disable fullscreen initially, set both displays explicitly, stretch window over combined display area and launch automatically. | Test actual monitor geometry, DPI/scaling, window manager restore and startup order on ROCK/Mint configuration. |

## Cross-track dependency graph

    Pinned FlightGear + SimGear source
               |
               +--> launcher/QML/network build and runtime checks
               |
               +--> base simulator + FGData package verification
                           |
                           +--> FG1000 / aircraft-specific EIS
                           |         +--> Archer live CHT verification
                           |         +--> Seminole dual-engine EIS
                           |
                           +--> JSBSim wildlife FDM prototypes
                           |         +--> ambient reduced-order dynamics
                           |         +--> collision/impact subsystem
                           |
                           +--> weather truth / cloud layers
                                     +--> cloud-immersion renderer
                                     +--> spatial reflectivity field
                                                 +--> weather radar

## Immediate priority order

1. **Apply and build the pinned patch stack.** The current branch's hosted source/static CI is green; apply both FlightGear and SimGear patches to the pinned source trees, then run the Qt/C++ build and networking checks on the ROCK board.
2. **Board-safe test pass.** Run the revised lock protocol on the ROCK board with interruption and restore tests before any long fleet runtime queue.
3. **Archer EIS validation.** Confirm live CHT and trace the remaining EIS fields; then decide whether the FG1000 startup-order difference needs a fix.
4. **Finish the existing aircraft baseline.** Rerun the JSBSim suites and complete the in-simulator performance/handling matrix before extending the aircraft fleet.
5. **Wildlife vertical slice.** First build one flyable JSBSim bird and one insect with sourced aero/biomechanics parameters; then implement ambient populations and game-theoretic behaviors; only then connect collision damage to aircraft.
6. **Weather vertical slice.** Establish a spatial weather truth model before presenting a localized radar display.

## Latest branch and CI checkpoint

- Pull request: [#14 — FlightGear audit: launcher, fleet safety, avionics, weather and wildlife](https://github.com/CosmicIndustries/fgfs-mga/pull/14)
- Branch: `audit/fix-carrier-demo-ci`
- Latest code head: `348ed5098914473244baac761f764c7c9b793dae`; the end-to-end FlightGear Telnet → geographic scenario → synthetic radar scan test was added at this head.
- Comparison with `main`: 140 commits ahead, 0 behind; 61 changed files.
- Earlier adapter/client head `7e088e256eceddb5df3bf27989aae8f9a67fbe68` passed both push and pull-request Launcher checks, including the standalone FlightGear read-only Telnet client test, and passed the FFB source checks.
- The end-to-end test added at `348ed5098914473244baac761f764c7c9b793dae` has fresh push and pull-request Launcher runs in progress; inspect those exact runs before treating this latest test revision as green.
- The Telnet client defaults to literal loopback, reads only four allowlisted values, sends no writes/Nasal/commands, and reports elapsed time for its sequential reads. FlightGear's server remains a privileged property-tree interface and must stay local.
- The Python path remains a low-rate synthetic training aid: no continuous high-rate telemetry stream, plugin/Nasal bridge, live reflectivity feed, aircraft radar controller, or cockpit display renderer.
- Hosted CI evidence does not prove a FlightGear/SimGear build on the ROCK 5B+, live avionics values, audio/FFB operation, wildlife runtime, or multi-display behavior.

## Evidence discipline

For every row, preserve four separate evidence levels:
1. **Documented:** source/research or architecture note exists.
2. **Static:** source, XML, patch, or shell invariants pass.
3. **Automated:** CI/unit/FDM test passes under its stated environment.
4. **Runtime/hardware:** actual FlightGear build and ROCK 5B+ hardware test passes.

Never promote an item to runtime/hardware complete because its static or hosted CI check passed. Update this radar when evidence changes, not simply when code is committed.
