# MGA Studio v0.7.1 (Panel Studio) — one window for every studio: Panel, Weather, Model, Hangar, Demo, Sound and World

Panel Studio is a universal FlightGear cockpit engineering environment. PSIR remains the canonical panel project representation; source aircraft files are read-only unless the user deliberately applies an exported livery texture.

## v0.7.1 (2027-01-01): military TAFs in the Weather Studio

- **Your station's TAF, explained:** each line of the TAF gets its meaning underneath: the lowest altimeter (QNH ... INS), turbulence (5-groups) and icing (6-groups) with their heights above the field, low-level wind shear, and NSW. Below that, what the military groups add: the pressure trend, the day's warmest and coldest (TX/TN, with a frost note at or below freezing), the hazards in force now, and the limited-duty remarks (LAST NO AMDS ... NEXT, LIMITED or AUTOMATED SENSOR METWATCH). A TAF written against the code manual (a typo in a real one) is read the way the manual would have it and the card says what was wrong; a group the manual doesn't define is listed as not decoded.
- **Military TAFs within 150 nm:** every current TAF in range from aviationweather.gov, military ones first, nearest first, each with its summary; "Show it above" puts one in the TAF card.
- **Fly a TAF's turbulence:** in Your next flights, tick "Fly a TAF's turbulence layers" and name the field. At launch fgfs-mga reads that TAF fresh (or the saved copy while it's still valid), takes the 5-group layers in force (prevailing; TEMPO left out) and the sky overlay's `mga-taf.nas` sets FlightGear's own turbulence entries inside each layer, at FlightGear's own scale (light 1/3, moderate 2/3, severe 1), full over the field and fading out between 5 and 10 statute miles. Icing is shown but not flown (FlightGear has no general airframe icing).
- Decoding follows AFMAN 15-124 "Meteorological Codes" chapter 1 (`backend/studios/taf.py`). Tests: `tests/test_taf.py` checks the manual's own example TAFs against the manual's own reading of them and 13 real military TAFs from Jan 1, 2027 (`tests/fixtures/`).

## v0.7.0 (2026-12-27): World Studio and community reuse integration

Open it with `fgfs-mga studio world` or `fgfs-mga studio [panel|weather|model|hangar|demo|sound|world]`.

- **World:** one view over the existing FlightGear/MGA world pipeline. It reports the local orthophoto tile inventory, available scenery tools, OSM2City launch options, forest/world LOD modules, wildlife and ambient-audio systems, plus the 16-domain world-acoustic catalogue and 207-record discovery summary.
- **Photo-scenery controls:** explicit buttons invoke the existing `fgfs-mga-photo-dds`, `fgfs-mga-photo-snow`, and `fgfs-mga-photo-season-fix` tools. DDS staging, enable/disable and shader patch/undo retain those tools' existing safety and backup behavior. The inventory scan is read-only; no downloads or installs run when the tab opens.
- **External photoscenery generator:** Útil Paisagem is detected only when a compatible executable is already on PATH. The inspected upstream v0.8.1 release publishes an x86_64 AppImage, not an aarch64 ROCK 5B+ binary; its source instructions require Python 3.15+. The tab reports this limitation and does not install the AppImage.
- **Community reuse:** `world/COMMUNITY-INTEGRATIONS.md` and `world/community-sources.json` record existing FlightGear capabilities, upstream links, compatibility and licence-review status. OSM2City is already integrated through FlightGear/TerraSync; it is not duplicated.
- **Sound discoveries:** the 207-record Freesound register remains a discovery-only candidate list. The current `mga-ambient` cutter and source-page licence gate remain authoritative; candidates are not silently added to the active sound manifest.

The World Studio offline switch blocks launching the external imagery fetcher. Local inventory reads and explicit local conversion/analysis tools remain available.

## v0.6.0 (2026-12-27): MGA Studio, every studio as a tab

Open it with `fgfs-mga studio [panel|weather|model|hangar|demo|sound]` (or `mga-studio`, or the launcher window's Setup menu once the menu-bar launcher is built). The tab bar sits across the top; the switch at the right end keeps every studio on saved data only (offline). The last tab and the offline switch are kept in `~/.config/fgfs-mga/studio/studio.json`.

- **Panel:** the existing Panel Studio, unchanged.
- **Weather:** live METAR and TAF for any airport (aviationweather.gov, then NOAA's text server, the same order as the launcher's live METAR), decoded into wind, visibility, weather, cloud, temperature and flight category; NOAA winds aloft blended for your spot the same way the in-sim `mga-winds` add-on does (nearest three stations, inverse distance squared); the GOES GeoColor picture for the region; a link to SKYNET WX. Build your own METAR from fields or six starting points (calm VFR, crosswind, MVFR, IFR fog, rain, thunderstorm), and set winds aloft to NOAA's, FlightGear's own or your own five levels. Save it for the next flight or every flight: fgfs-mga reads `~/.config/fgfs-mga/studio/weather.json` at launch (`tools/studio_args.py`, plain Python) and adds `--metar` with live weather off and the aloft levels. It is left out when the launcher window, a carrier start, a demo, the training preset or command-line weather sets the weather, and `--no-studio-weather` leaves it out for one flight. Everything fetched is cached, so offline shows the last copy with its age.
- **Model:** the ground-attitude test ("this is how we test planes"): the exterior model is read from the -set.xml (model XML, offsets, AC3D files and sub-models; cockpit, light cones and effect shapes left out), the main wheels are found (tricycle or tailwheel), the model is pitched about them in steps and each part's ground clearance is listed, with the tail-strike angle and a side view.
- **Hangar:** pick a fleet plane and its paint, compare it with another real build, and fly it. Book numbers come from `launcher/fleet-specs/fleet-specs.json` with their sources (hover a figure); engine and propeller come from the installed flight model; paint is one of the package's own liveries. Real, certified configurations and published figures only.
- **Demo:** make your own demos (aircraft, airport, runway, parking or in the air, time, view, weather) saved as `~/.config/fgfs-mga/studio/demos/NAME.json`; `fgfs-mga demo NAME` flies them beside the built-in catapult, trap and walker.
- **Sound:** opens MGA Sound Studio inside the window when it is installed (`mga-sound-studio serve`), or says how to get it.

Tests: `tests/test_studios.py` (Weather, Model, Demo, Hangar and existing studios); `tests/test_world_studio.py` (local world inventory, safe tool dispatch, offline guard, executable architecture and FG_ROOT routing); `tools/studio_ui_check.py OUT_DIR` opens the whole window offscreen, clicks through every tab including World and saves a picture of each.

## 2026-12-28: manufacturer-wide avionics inventory and integration register

The market catalogue now includes a multi-OEM expansion covering Honeywell Aerospace, Collins Aerospace, Universal Avionics, Moog/Genesys Aerosystems, Thales, Astronautics, Safran and Boeing Global Services. The source-backed records include integrated flight decks, installed-base systems, FMS products, helicopter suites, standby instruments, navigation sensors and flight-control systems.

- `data/market_instruments.json` is the product and instrument-function reference catalogue. It now contains **357 records: 243 named products and 114 generic instrument-function types**. It does not claim every product is available for every aircraft, currently orderable, approved for a given installation, or already ported into FlightGear.
- `data/avionics_integrations.json` tracks implementation evidence separately across FlightGear, Panel Studio and Panel Trainer. It distinguishes `native-runtime`, `offline-renderer`, `market-reference-only`, `not-yet-audited` and `not-implemented`.
- `backend/avionics_registry.py` validates registry IDs, surface statuses and references to product records. Unknown integration state remains `not-yet-audited`; it is not treated as proof that upstream FlightGear lacks an implementation.
- The Market Catalog joins each product record to its integration entry and displays separate FlightGear, Panel Studio and Panel Trainer statuses. Products without a product-specific audit default to `not-yet-audited` / `market-reference-only` / `not-implemented` rather than being presented as ports.
- The current reference integration is FlightGear FG1000/G1000, with existing G5, GNS 530 and GMA 1347 local trainer/import work recorded separately. Product-level OEM entries now distinguish market references from descriptive layout profiles; neither state implies a FlightGear runtime port or a Panel Trainer course.
- Validation coverage: `tests/test_market_catalog.py` and `tests/test_avionics_registry.py` check source references, unique IDs, product linkage and the distinction between catalogue presence and runtime integration.

Manufacturer product records are research metadata, not permission to copy proprietary firmware, artwork or databases. Implementations should use documented behavior with original, licensed or independently authored assets, and keep simulator data distinct from operational or certified avionics data.



### Cross-OEM display architecture profiles (2026-12-28)

The display-style data now includes eleven additional source-backed OEM architecture profiles:

- **Honeywell:** Anthem's configurable architecture is represented without inventing a universal screen count; Primus Epic is scoped to the PC-24 ACE four-display (four 12-inch) arrangement; Primus Apex records two PFDs plus one or two MFDs and the documented 10.4-/15-inch display options.
- **Collins Aerospace:** Pro Line Fusion captures the three-display, 14-/15-inch family reference and its touch/trackball interaction.
- **Universal Avionics:** InSight records the EFI-1040 PFD/MFD display area, ECDU interaction, selectable layouts, synthetic vision and federated-system interfaces. Its image area is not misrepresented as a diagonal screen size.
- **Moog / Genesys:** one profile distinguishes IDU-1380, IDU-680 and IDU-450 capabilities while preserving the family's fixed-wing and rotorcraft flexibility.
- **Thales:** MEGHAS is represented as a modular helicopter equipment family (VEMD, CAD, SMD45/SMD68 and associated modules), not a fictitious fixed-count cockpit. FlytX is separately scoped to the H160/Guépard programme announcement. IESI is a separate single-LRU 3-ATI helicopter standby instrument, with measured active-area and resolution data from its January 2025 datasheet.
- **Astronautics:** Badger Pro+ records the 6 × 8-inch display format and PFD/MFD, engine, synoptic, checklist, video and NVG capability set without assuming a universal display count.
- **Boeing:** BFMS is scoped to the 737 MAX / Next-Generation 737 FMS. Its existing CDU and optional touchscreen TCDU are represented as control interfaces, not mistaken for primary flight displays.

Each profile is marked layout-profile-only. The profile describes published architecture and supported capabilities; it does not reproduce OEM firmware, proprietary artwork, certification data, a live FlightGear renderer or a Panel Trainer lesson. Product-level entries in the avionics integration register keep FlightGear at not-yet-audited and Panel Trainer at not-implemented until those implementations are independently demonstrated. **Safran UCAP/APIRS/SkyNaute/AFCS** is intentionally documented as a systems stack—computing, inertial reference, hybrid navigation and aircraft-specific flight control—not as a cockpit display style. Sources are linked directly from each profile.

### Shared avionics-state foundation (first runtime integration)

- `backend/avionics_core.py` is Qt-free and defines immutable normalized signal values, source-property provenance, and explicit `valid`, `invalid`, `unavailable` and `stale` quality states.
- `FlightGearAvionicsAdapter` consumes only the exact read-only properties already exported by Panel Studio's generic UDP telemetry listener. It normalizes units and heading, rejects non-finite data, and never maps a missing signal to zero.
- `FlightGearTelemetry.avionicsState` and `AppBridge.liveAvionicsState` expose the normalized model to QML. Live Preview shows canonical airspeed, position altitude, indicated altitude, vertical speed, heading, engine RPM and manifold pressure alongside the original raw channels. Panel Trainer also shows a read-only live reference for airspeed, indicated altitude, vertical speed and heading when telemetry is connected.
- Generic airspeed and position altitude are deliberately not relabelled as indicated airspeed or indicated altitude. Those concepts stay separate until an aircraft/device-specific binding proves their relationship.
- The managed UDP export now appends the distinct FlightGear indicated-airspeed property (`/instrumentation/airspeed-indicator/indicated-speed-kt`). The listener still accepts older 17-channel packets, and blank/missing values remain unavailable rather than being shifted or replaced with zero.
- The Garmin G1000 PFD trainer has an explicit **Import fresh FlightGear snapshot** action. It copies only valid, fresh pitch, roll, IAS, indicated altitude, vertical speed, indicated heading, barometric setting and groundspeed values into the local trainer state. Missing, stale or invalid indications are skipped; selected bugs, slip, CDI/nav state, TAS and all other unsupported indications remain trainer-owned or unavailable.
- The Garmin G5 trainer exposes the same one-shot import pattern for pitch, roll, IAS, indicated altitude, indicated heading, groundspeed and barometric setting. Its slip/skid and selected-altitude bug remain manually controlled training values.
- This is a one-shot read-only snapshot import, not continuous live avionics emulation, not Garmin firmware, and not a path for changing FlightGear aircraft controls, radios or navigation equipment. The G1000 trainer's MFD pages and procedural interactions remain local training simulations.
- This is a read-only common data foundation, not yet a G1000 runtime renderer or manufacturer-specific avionics port. Panel Trainer has not yet switched its device lessons to consume the live state.

### Mod Integrations workspace (2026-12-28)

The **Mod Integrations** workspace adds four tabs on top of the shared feed:

- **Engine / Electrical** monitors FlightGear's engine[0]/engine[1] properties, including RPM, manifold pressure, fuel volume/mass flow, oil pressure/temperature, EGT/CHT, turbine N1/N2/EPR, propeller RPM/torque, tank quantities, common electrical switch/supplier states and bus outputs. It never derives an oil/fuel/electrical reading from throttle or RPM. Unpublished aircraft-specific values stay unavailable.
- **FDLAS** reads a summary interface published by `mga-fdlas` under `/sim/fdlas/live`. Live normal/longitudinal/lateral load and rate channels, flight phase, recording/sample count, peak load, last landing and last takeoff are exported. Numeric event metrics are paired with explicit validity flags. The existing FDLAS recorder remains responsible for its configured-rate JSONL file and sidecar.
- **Weather Radar** mirrors `/instrumentation/mga-wxradar` mode, source, range, tilt, gain, live-region/sweep counts, status and weather-provider metadata. The PPI image, antenna sweep and instructor controls remain in FlightGear; Panel Studio does not synthesize a second radar screen.
- **Red Griffin ATC** inspects `~/.fgfs/Export/RedGriffinATC-config.xml` for the configured callsign and aircraft type. It can refresh or open that file. This proves only that the configuration file is present/readable; it is not evidence that the external plugin is running or connected.

The UDP protocol keeps the original 17 channels as its required prefix and appends optional numeric and string channels. Old 17-channel exports still parse, empty optional columns remain unavailable, and mode/status strings stay strings. The listener remains read-only; none of these screens can write aircraft controls or add-on properties.

**Rotorcraft avionics target:** Garmin's G5000H UH-60L modernization announcement is catalogued separately from the G1000/G1000 NXi family. The source describes a four-screen, four-touch-controller cockpit with HSVT, HTAWS, multi-pane PFD/MFD presentation, mission/stores interfaces, ADS-B, TCAS II, datalink weather, GWX weather radar and GRA 5500 radar-altimeter options. The GRA 5500 is separately indexed. Both entries are marked manufacturer-announced. Panel Studio also has a descriptive `g5000h-uh60-style` four-display cockpit-layout profile, recorded as `layout-profile-only`; FlightGear remains not-yet-audited and Panel Trainer remains not-implemented. This is a rotorcraft integration target, not a working G5000H renderer or FlightGear port.

**Engine-model lead:** FlightGear's Velocity XL RG (Buckaroo's Hangar) is a useful candidate for aircraft-specific validation because its documentation describes a custom engine model with temperature/fuel-flow monitoring and a fully modeled electrical system. The generic screen can display standard FlightGear engine properties when that aircraft publishes them, but no dedicated Velocity-specific adapter or aircraft package is bundled here. AngeTheGreat's Engine Simulator is a separate standalone combustion/audio simulator, not a FlightGear add-on; no live connection is claimed.


## v0.5.23 (2026-12-17): every aircraft variant, cockpit profiles and display styles

- **Every variant opens.** A variant `-set.xml` that inherits `<sim><model><path>` (and its description) from the file it includes is now offered in the 3D cockpit list; before, such variants were skipped (the stock C172P's six variants all were). `Aircraft/<folder>/...` paths now resolve in any aircraft folder, as FlightGear does, not only one literally called `Aircraft`.
- **Cockpit profiles** (`backend/cockpit_profiles.py`): for each variant, the flight model, how many engines of what kind (a package that picks one of two engines with `active-engine` counts as one), the display suite it runs today (FG1000 PFD only, PFD and MFD, PFD and MFD with the two-engine strip, the Cosmic next-gen Canvas suite, or analog) and the engine properties each indication must read.
- **Display styles** (`data/display_styles.json`): analog, G1000 NXi-style (FlightGear's FG1000), G3000-style, G2000-style, AXIS-style and the Cosmic Canvas suite, as layout and capability profiles with the Garmin pages they were taken from. `check_style()` says whether a style fits an aircraft and why not (wrong class of aircraft, engine count, a twin without the two-engine strip, or an onboard radar on AXIS, which does not support one). These are descriptions for laying out and checking cockpits, not Garmin software or artwork.
- **Every-aircraft check**: `python3 tools/audit_every_aircraft.py --fg-root ~/.fgfs/fgdata_2024_1 ~/.fgfs/Aircraft` lists each variant, whether its 3D cockpit builds, its profile and the styles that fit; exit code 1 if any cockpit fails to build.
- Not yet in the window: the profiles and styles are in the backend and the check tool; the QML pages do not show them yet.

## Update the existing ROCK 5B installation

Extract the project update into the existing project directory. The archive/project root contains `main.py`, `backend/`, `qml/`, `tests/`, and `vendor/`.

Preserve the existing virtual environment:

```bash
cd ~/Downloads/panel_studio_app/panel_studio_app
source .venv/bin/activate
python -m pip install -r requirements.txt
./run.sh --aircraft-root "$HOME/.fgfs/Aircraft" --fg-root "$HOME/.fgfs/fgdata_2024_1"
```

## v0.5.5 workspaces

### Flight Asset Foundry integration
- Uses the installed Flight Asset Foundry package as the vector asset library and export pipeline.
- The Foundry integration keeps original sources untouched and stores generated masters plus manifests in its export library.
- Livery registration decals are generated as genuine SVG path outlines and filed into Foundry as validated vector masters.
- Explicit VTracer mode can be used on selected cockpit instrument artwork; it is an approximation and requires visual QA. Auto mode remains conservative.

### Cockpit loading performance
- Cockpit XML is parsed promptly and the instrument/component layout appears immediately.
- Texture and instrument artwork rendering runs in a single background worker; it no longer blocks Qt's UI thread.
- A busy indicator and rendering status are shown while the static artwork is prepared.
- Render results are cached by panel XML, instrument XML, source modification times, and component dimensions. Reopening unchanged panels reuses the cached artwork.
- New aircraft/project selections invalidate stale background results so an older render cannot overwrite the current cockpit.

### FlightGear 3D cockpit import
- Aircraft selection discovers `*-set.xml` model profiles and follows `PropertyList include` inheritance plus indexed `<model n="…">` overrides.
- The 3D profile selector exposes the installed PA-28 variants, including the MGA Archer TX and MGA Archer trainer.
- Model XML traversal resolves nested model references, placements, rotations and static scales.
- AC3D cockpit geometry, UVs, materials and referenced textures are assembled into a local OBJ/MTL asset, then converted by Qt Quick 3D Balsam into a native Quick 3D scene.
- Mesh assembly and Balsam conversion run in a background worker; the viewport itself renders on the GPU through Qt Quick 3D/OpenGL RHI.
- The viewport supports interactive orbit/zoom controls. The ROCK 5B launcher removes the desktop's inherited `QT_QUICK_BACKEND=software` override and selects the OpenGL RHI backend for Mali-G610 acceleration.
- The preview imports static geometry/materials. It does not execute FlightGear animations, interactive hotspots, or runtime-generated avionics displays such as the G1000 screens.

### Cockpit Studio and instrument catalogue
- Indexes FlightGear instrument XML definitions from shared data and aircraft folders.
- Reads dimensions, layers, textures, switches, actions, and property references.
- Resolves and displays static FlightGear instrument artwork in the cockpit editor.
- Supports PSIR positioning, geometry edits, duplicate/delete, undo/redo, and JSON save.
- The Foundry button in the component inspector can generate an editable SVG candidate for a selected XML instrument.



### OEM cockpit layout profiles
- Cockpit Studio has a sourced **OEM Display Profile** selector connected to `data/display_styles.json`.
- When a profile publishes display/module roles, **Place references** adds editable PSIR display placeholders to the canvas. Each placeholder retains its profile ID, role, optional-equipment flag, status and source URLs.
- The placeholders are explicitly non-operational reference geometry: they are not OEM software, certified artwork, live FlightGear displays or proof of installed equipment. A family profile with no published fixed screen count (such as Anthem or FlytX) does not fabricate a screen arrangement.
- A local aircraft model profile is checked for aircraft-class and engine-count compatibility. Mismatches are shown rather than silently treated as a fit.
- **Study** opens the matching OEM Systems Lab curriculum where one exists. Profile sources and trainer source links remain available from their respective workspaces.

### Panel Trainer
- Loads six real FlightGear instrument illustrations: airspeed, attitude, altimeter, heading, turn coordinator, and vertical speed.
- Each visual lesson explains the instrument principle and gives specific features to inspect.
- Includes an interactive pitch/bank attitude-indicator lab and a knowledge-check reveal.
- **Garmin Avionics Trainer:** uses installed G5, GNS 530, G1000 PFD/MFD and GMA 1347 artwork with a local procedural curriculum.
- **OEM Systems Lab:** 18 source-linked familiarization courses / 54 active-recall lessons for G5000H, GRA 5500, Honeywell Anthem / Primus Epic / Primus Apex, Collins Pro Line Fusion, Universal InSight, Genesys IDUs, Thales MEGHAS / FlytX / IESI, Astronautics Badger Pro+, Boeing 737 BFMS, the Safran helicopter systems stack, legacy Honeywell Primus 1000/2000, Collins Pro Line 21/FCS-7000, Universal UNS-1 FMS variants, and Thales FMS200/TopAxyz.
- OEM courses compare architecture, display roles, data sources and integration limits. They are offline conceptual lessons—not operational device simulations, approved checklists, type-specific procedures or substitutes for current AFM/POH/OEM manuals and instructor guidance.
- Opens on its own with `./run.sh --page trainer` (or `--page garmin` for the Garmin trainer), or `fgfs-mga trainer [garmin]` from the launcher. `--page` also takes `overview`, `library`, `cockpit`, `catalog`, `systems`, `live` and `livery`.

### Systems Graph
- Extracts property references from selected instrument XML definitions.
- Scans aircraft `Systems/` XML and `Nasal/` scripts for exact property writers/readers.
- Draws discovered system, property, transform, and cockpit-indication relationships.
- Leaves unmatched inputs unresolved instead of inventing dependencies.

### Live Preview
- Listens for read-only FlightGear UDP telemetry on `127.0.0.1:5621`.
- Tracks 17 core channels and property references discovered from the cockpit graph.
- Generates a managed FlightGear generic-protocol XML under `$FG_ROOT/Protocol/panel-studio-live.xml`.
- It does not send control commands to FlightGear. After preparing the protocol, restart FlightGear with the displayed `--generic=socket,out,...` argument.

### Livery Studio
- Opens FlightGear texture files and previews the complete UV texture.
- Edits registration text, X/Y placement, font size, and color.
- Supports direct drag placement on the UV preview; both mirrored decals move together, with sliders available for fine adjustment.
- Produces transparent SVG path outlines for the two mirrored call-sign decals; the glyphs are paths, not raster text or font-dependent SVG text.
- Exports a PNG delivery texture without changing the selected source.
- **Apply to PA-28 aircraft** creates a timestamped backup beside the original PNG before replacing it.
- The MGA PA-28 default texture is `PA28/Models/Liveries/MGA-N0MGA.png`.

## MGA PA-28 livery correction

The default registration offset is now −16 texture pixels. That moves both `N0MGA` decals 8 additional pixels upward from the previous −8 px placement, toward the fuselage stripe. The two mirrored projections remain linked. The source texture is 2048×2048 RGBA; original shading, paint stripes, and the remaining UV artwork are retained.

A backup of the pre-edit texture is stored beside the live file with a `.pre-livery-editor-YYYYMMDD-HHMMSS` suffix. The editable call-sign master is also stored in Flight Asset Foundry under `exports/typography_placard/`.

## Render fidelity and limitations

- 2D `Panels/*.xml` aircraft use the 2D panel importer. Aircraft such as the custom PA-28, whose cockpit is declared through 3D model XML and AC3D meshes, use the separate 3D model-profile importer.
- The 3D preview is geometry/material based, not a running FlightGear instance. Dynamic needles, switches, property-driven animations, pick actions and runtime-generated G1000 display content are not evaluated in this offline preview.

Panel artwork rendering is design-time/static. The application does not yet execute the full FlightGear property tree or every runtime behavior:
- Property-driven needle rotations and shifts are not animated in the static editor preview.
- Conditions and property-dependent switch states use a neutral/first-branch preview.
- Interactive hotspots are catalogued but not executed.
- The 3D mesh/texture import and GPU viewport are implemented; FlightGear runtime animations, live avionics screen content, and cockpit interaction are not yet evaluated by the offline editor.

VTracer tracing is an approximation, never lossless vectorization. Photographs and detailed aircraft textures should remain raster. The MGA registration decal is different: its glyph outlines are generated as true vector paths.

## GPU viewport requirements

- PySide6/Qt 6 with the `QtQuick3D`, `QtQuick3D.Helpers`, and `QtQuick3D.AssetUtils` QML modules.
- The PySide6 Balsam asset converter shipped in the PySide6 installation.
- A working Qt Quick 3D graphics backend. On the ROCK 5B, Panel Studio selects the OpenGL RHI backend so rendering uses the Mali-G610 instead of CPU software rendering.
- The 2D-only editor and trainer still use Qt Quick; aircraft 3D preview is enabled when the selected aircraft provides FlightGear model profiles and AC3D assets.

## 3D translation gizmo

- In Cockpit Studio, load a 3D aircraft profile and open **3D Inspect**. Select a mesh-owning model reference, then enable **Viewport Move**.
- The viewport overlays camera-projected X/Y/Z handles on the selected model origin. Drag a colored axis handle to translate only along that FlightGear axis.
- Translation snapping is selectable at 1 cm, 5 cm, or 10 cm. Numeric translation overrides remain available in the inspector.
- A drag is committed as one project edit, so it participates in undo/redo. The override is stored in the cockpit project; source XML, AC3D, and texture files remain read-only.

## Source handling

- Original aircraft XML, model files, and artwork are not modified by browsing or previewing.
- Livery PNG export does not modify the aircraft.
- Applying a livery is explicit and creates an adjacent timestamped backup first.
- The Foundry stores its SVG masters and manifests separately from aircraft source files.
