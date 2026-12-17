# System state

_Last updated 2026-12-17._

## Known-good reference
- `main` head before the 2026-12-17 launcher round: `20e08ae`. Last code checkpoint before docs: `603ec5f` (2026-12-13).
- Launcher: `fgfs-mga` 1.4.0 (sound-test). Latest binary release: `v2024.1.7-mga3` (2026-11-25); it predates the Demos page and Test sound patch.
- Target: FlightGear 2024.1.7 on a ROCK 5B+ (aarch64), launched through the `fgfs-mga` launcher.
- CI on `main`: 17 GitHub Actions workflows (bench checks, launcher, prep, FFB, AeonWave copy, FGData extraction/integrity, next-gen aero, panel studio catalog, weather training, wildlife models, world scenery, repo static integrity, engineering audio, build script).

## Layout
- `panel-studio/` Panel Studio 0.5.22 cockpit engineering app (PySide6/QML; `./install.sh`, `./run.sh`; tests in `panel-studio/tests`). Merged from `panel-studio-v0.5.5` on 2026-12-17.
- `flightgear-2024.1.7/` FlightGear patches, applied in this order: `flightgear-mga-on-2024.1.7.patch` (with `flightgear-new-files.tgz`), then the stand-alone `flightgear-launcher-carrier-search.patch`, `flightgear-sky-*.patch` and `flightgear-launcher-demos-sound-test.patch` (`patch -p1`).
- `launcher/` launcher source and generated installer (`launcher/build.sh` regenerates `install-fgfs-mga.sh`; CI fails if the generated file is stale).
- `tests/bench/` cloud test bench: builds a headless FlightGear 2024.1.7 matching the board and flies a scripted PA-28 pattern through `fgfs-mga` (see its README). Not for the board.
- `aircraft/` fleet aircraft and add-ons; `world/` scenery planning tools; `engen/` engine sound tools; `ffb-driver/`, `aeonwave/`, `audio-fix/`, `simgear/`, `flightgear-2024.1.7/` build and patch material; `tests/`.

## Open work
- Cloud test bench: flies at PHNL (fgdata scenery) because TerraSync's servers were unreachable from the sandbox that built it; KEZM needs its TerraSync tile copied into the bench. Sentry and VR are off on the bench (no SDK/OpenXR); the AeonWave build is not on the bench.
- Board run of the 2026-12-17 launcher round: apply `flightgear-launcher-demos-sound-test.patch` in the board's FlightGear 2024.1.7 source tree, rebuild both builds, reinstall `fgfs-mga`, then open `fgfs-mga gui` and try Demos and Test sound (a 2-minute check).
- Branch `panel-studio-v0.5.5` is now merged into `main`; deleting it needs the owner's OK.
- Draft PR #15 (F-22 startup flip, Archer aileron response): not merged.
- Draft PR #16 (forest canopy LOD export): not merged.
- Many feature branches remain on the remote (for example `ag-round4`, `f22-round`, `supersonic`, `cockpits-r5`); which are still needed is not recorded **(inferred: several are merged or superseded)**.

- Sky round 2 (branch `sky-round2`, draft PR): satellites and the high-altitude globe tested on the cloud bench only; board check (2 minutes, through `fgfs-mga`, at night with live elements) still to do. NOAA winds aloft added on the same branch, tested on the cloud bench with saved made-up bulletins only (aviationweather.gov is not reachable from the sandbox); the live fetch is first tried on the board. Fly-through clouds from the same package are not started. Daylight stars need a SimGear patch.

## Board notes
- The board clone at `~/builds/fgfs-mga-repo` may carry local commits that are not on `main`; push other work from a worktree based on `origin/main`.
