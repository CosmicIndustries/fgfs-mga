# Panel Studio v0.5.24 — Flight Asset Foundry, visual trainer, systems graph, live telemetry, and Livery Studio

Panel Studio is a universal FlightGear cockpit engineering environment. PSIR remains the canonical panel project representation; source aircraft files are read-only unless the user deliberately applies an exported livery texture.

## v0.5.24 (2026-12-24): trainers for the NXi, the GTN and the ag lightbar

- **Garmin avionics trainers** gains three units, picked in SELECT GARMIN UNIT: **G1000 NXi PFD (Archer TX)** (MAP/HSI > LAYOUT softkeys, the HSI map and range, runway distance remaining on a takeoff roll slider, the COM1 station name), **GTN 750 / 650-style (Arrow)** (COM/NAV keypad and swap, Direct-To, flight plan legs, Nearest, CDI, range, 750 and 650 sizes) and **Ag swath lightbar (Air Tractor)** (A/B line, next and previous swath, width, spray, a cross-track slider). Each has its own course (`g1000-nxi-features`, now on its own unit instead of the plain G1000 PFD, `gtn-nav-com-basics`, `lightbar-ab-swaths`), 3 lessons each.
- They match fgfs-mga's in-sim versions (`CosmicNXi.nas`, the `mga-gtn` and `mga-lightbar` add-ons): same ranges, the same 3000/2000/1000/500 ft calls, the same COM band checks, the same 25 lights at 1.6 ft with green, amber and red.
- `backend/avionics_trainer.py` (new) draws all three from scratch with QPainter and holds their rules as plain functions; they need no installed artwork, so they always open. Not Garmin software, artwork or fonts, no navigation database: waypoints are a made-up training set, and COM1 knows KEZM tower and ground only.
- Tests: `tests/test_avionics_trainer.py` (rules) and a new case in `tests/test_garmin_curriculum.py` (the units open, draw and drive their courses).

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

### Panel Trainer
- Loads six real FlightGear instrument illustrations: airspeed, attitude, altimeter, heading, turn coordinator, and vertical speed.
- Each visual lesson explains the instrument principle and gives specific features to inspect.
- Includes an interactive pitch/bank attitude-indicator lab and a knowledge-check reveal.
- The Garmin avionics trainers cover the G5, GNS 530, G1000 PFD and MFD, GMA 1347, the G1000 NXi features, a GTN 750/650-style nav/com and an ag swath lightbar.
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
