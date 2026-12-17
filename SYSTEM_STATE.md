# System state

_Last updated 2026-12-17._

## Known-good reference
- `main` head: `603ec5f` (2026-12-13).
- Target: FlightGear 2024.1.7 on a ROCK 5B+ (aarch64), launched through the `fgfs-mga` launcher.
- CI on `main`: 16 GitHub Actions workflows (launcher, prep, FFB, AeonWave copy, FGData extraction/integrity, next-gen aero, panel studio catalog, weather training, wildlife models, world scenery, repo static integrity, engineering audio, build script).

## Layout
- `launcher/` launcher source and generated installer (`launcher/build.sh` regenerates `install-fgfs-mga.sh`; CI fails if the generated file is stale).
- `aircraft/` fleet aircraft and add-ons; `world/` scenery planning tools; `engen/` engine sound tools; `ffb-driver/`, `aeonwave/`, `audio-fix/`, `simgear/`, `flightgear-2024.1.7/` build and patch material; `tests/`.

## Open work
- Branch `fdlas-phase1`: FDLAS recorder and landing monitor add-on (`launcher/addons/mga-fdlas`). Tested in headless FlightGear 2020.3 (c172p); not yet run in FlightGear 2024.1.7 on the board with the PA-28-161. On the board it records to `~/.fgfs/Export/fdlas/`.
- Draft PR #15 (F-22 startup flip, Archer aileron response): not merged.
- Draft PR #16 (forest canopy LOD export): not merged.
- Many feature branches remain on the remote (for example `ag-round4`, `f22-round`, `supersonic`, `cockpits-r5`); which are still needed is not recorded **(inferred: several are merged or superseded)**.

## Board notes
- The board clone at `~/builds/fgfs-mga-repo` may carry local commits that are not on `main`; push other work from a worktree based on `origin/main`.
