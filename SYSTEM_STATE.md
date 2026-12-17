# System state

_Last updated 2026-12-17 (merge of PRs #17 to #24)._

## Known-good reference
- `main` after the 2026-12-17 merge of PRs #17 to #24 (draft PR #25, branch `integrate-2026-12-17`). Rollback point before it: `c7ea0cb` (cloud test bench). Earlier: `82f0353` (launcher round), `20e08ae` (docs files), `603ec5f` (2026-12-13).
- Launcher: `fgfs-mga` 1.5.0 on `main` (sound-test, `--pilot` and `logbook`, Cabri and graphics switches, satellites and NOAA winds aloft, `--lesson` and `trainer`). Default `ADDONS`: `mga-logbook Logbook ATCChatter SpokenATC SpokenGCA PAR RedGriffinATC landing_rate which-runway mga-checklist mga-seasons mga-carrier-live mga-fdlas mga-wxradar mga-efb mga-lessons`. Latest binary release: `v2024.1.7-mga3` (2026-11-25); it predates the Demos page and Test sound patch.
- None of the merged work has had its 2-minute board flight yet; the board steps are listed under Open work.
- Target: FlightGear 2024.1.7 on a ROCK 5B+ (aarch64), launched through the `fgfs-mga` launcher.
- CI on `main`: the workflows in `.github/workflows/`. Known reds on `main` before and after this merge: the F-22 standalone dynamics check (fixed on held PR #15), SonarCloud, the syntax sweep (cancelled), and the strict next-gen jet checks (BLOCKED results fail the job by design, see DECISIONS.md).

## Layout
- `panel-studio/` Panel Studio 0.5.22 cockpit engineering app (PySide6/QML; `./install.sh`, `./run.sh`; tests in `panel-studio/tests`). Merged from `panel-studio-v0.5.5` on 2026-12-17.
- `flightgear-2024.1.7/` FlightGear patches, applied in this order: `flightgear-mga-on-2024.1.7.patch` (with `flightgear-new-files.tgz`), then the stand-alone `flightgear-launcher-carrier-search.patch`, `flightgear-sky-*.patch` and `flightgear-launcher-demos-sound-test.patch` (`patch -p1`).
- `launcher/` launcher source and generated installer (`launcher/build.sh` regenerates `install-fgfs-mga.sh`; CI fails if the generated file is stale).
- `tests/bench/` cloud test bench: builds a headless FlightGear 2024.1.7 matching the board and flies a scripted PA-28 pattern through `fgfs-mga` (see its README). Not for the board.
- `aircraft/` fleet aircraft and add-ons (`aircraft/liveries/` MGA paint for FGAddon stand-ins, `aircraft/cabri-g2/` Cabri G2 on the R22); `world/` scenery planning tools; `engen/` engine sound tools; `ffb-driver/`, `aeonwave/`, `audio-fix/`, `simgear/`, `flightgear-2024.1.7/` build and patch material; `tests/`.

## Open work
- Fleet round 4 (PR #22, merged 2026-12-17): board 2-minute checks still to do: `bash aircraft/cabri-g2/install-cabri.sh` then `fgfs-mga cabri` (hover with right pedal, rotor near 530 rpm); `bash aircraft/liveries/install-mga-liveries.sh` then `fgfs-mga zlin` and `fgfs-mga c182`; frame rate of balanced with 4x anti-aliasing at KEZM in daylight.
- The cloud bench breaks up YASim helicopters (stock R22 too) and the F-22 in in-air starts; fixed-wing YASim/JSBSim GA planes fly. Cause not found.
- Cloud test bench: flies at PHNL (fgdata scenery) because TerraSync's servers were unreachable from the sandbox that built it; KEZM needs its TerraSync tile copied into the bench. Sentry and VR are off on the bench (no SDK/OpenXR); the AeonWave build is not on the bench.
- Sound round (PR #18, merged 2026-12-17): on the board, rebuild libaax with `aeonwave/aeonwave-fixed-build.sh` (adds the neon64 fixes; the signal fix is already in the board's lib) and rerun `aircraft/real-sounds/install.sh` for the Arrow horn, then one 2-minute Arrow flight. FlightGear itself is still silent on the board (open, shared with the EnGen task); the air-density sound patch stays at `~/backups/air-sound-20261210/` on the board until sound works.
- Board check of the avionics round (PR #21, merged 2026-12-17): install (`bash install.sh`, then copy `aircraft/fleet-round/built/SenecaII/*` into `~/.fgfs/Aircraft/SenecaII/` and `built/PA28/Models/Cosmic-G500/glass.nas` over the PA28 copy, because `cp -rn` keeps old files), `fgfs-mga seminole-nxi fast` for 2 minutes: engines start, MFD strip shows both; Ctrl-Y radar with Radar > practice cell; Ctrl-E flight bag. A user `ADDONS=` line in `~/.config/fgfs-mga/config` must also list `mga-wxradar mga-efb`.
- Board check of the avionics round: install (`bash install.sh`, then copy `aircraft/fleet-round/built/SenecaII/*` into `~/.fgfs/Aircraft/SenecaII/` and `built/PA28/Models/Cosmic-G500/glass.nas` over the PA28 copy, because `cp -rn` keeps old files), `fgfs-mga seminole-nxi fast` for 2 minutes: engines start, MFD strip shows both; Ctrl-Y radar with Radar > practice cell; Ctrl-E flight bag. A user `ADDONS=` line in `~/.config/fgfs-mga/config` must also list `mga-wxradar mga-efb`.
- Board: `seminole` and `seminole-nxi` need `aircraft/real-sounds/install.sh` run (it makes `PA44-180-sound.xml`), or FlightGear 2024.1 shows an Error Report window at start.
- Seminole flight model NaN on an in-air start, seen in the cloud with FG 2020.3 and the 2019 SenecaII; check on the board.
- Panel Studio: show cockpit profiles and display styles in the window (backend and CLI only so far).

- Training lessons (PR #24, merged 2026-12-17): `mga-lessons` add-on with the scored Warrior pattern, straight-and-level drill, KEZM-KMCN cross-country, R22 straight-in autorotation and the KMCN ILS RWY 5 approach. Board step left: install, then a 2-minute check via `fgfs-mga --lesson warrior-pattern` (lesson starts, coach window opens with Ctrl-D). Board steps also include `fgfs-mga r22 --lesson r22-autorotation` (start on the ground). Panel Trainer opens on its own with `fgfs-mga trainer` (or `trainer garmin`) once Panel Studio's `./install.sh` has been run on the board. Not built: an R44 autorotation (FlightGear's R44 rotor speed doesn't match the real one's scale).
- Board run of the 2026-12-17 launcher round: apply `flightgear-launcher-demos-sound-test.patch` in the board's FlightGear 2024.1.7 source tree, rebuild both builds, reinstall `fgfs-mga`, then open `fgfs-mga gui` and try Demos and Test sound (a 2-minute check).
- Branch `panel-studio-v0.5.5` is now merged into `main`; deleting it needs the owner's OK.
- FDLAS (PR #17, merged 2026-12-17; analysis in Open-FOQA PR #1): FDLAS recorder and landing monitor add-on (`launcher/addons/mga-fdlas`). Tested in headless FlightGear 2020.3 (c172p); not yet run in FlightGear 2024.1.7 on the board with the PA-28-161. On the board it records to `~/.fgfs/Export/fdlas/`.
- Strict jet tests (PR #19, merged 2026-12-17): stricter next-gen jet tests. Under the new rules no aircraft is all-green; most speed and every takeoff-performance result is BLOCKED for lack of published figures. Full-fleet rerun passed as a test run (all eleven completed); verdicts in `aircraft/next-gen/results/strict-criteria-2026-12-17.md`. Merged at the user's ask on 2026-12-17.
- Draft PR #15 (F-22 startup flip, Archer aileron response): held on 2026-12-17; its F-22 board run still exits early and it belongs to the military jets package.
- Draft PR #16 (forest canopy LOD export): held on 2026-12-17; not part of the 2026-12-17 packages.
- Checklists and logbook (PR #20, merged 2026-12-17): seven written checklists, run-time tie pruning, `mga-logbook` add-on, `fgfs-mga --pilot` and `fgfs-mga logbook`. Tested headless on FlightGear 2020.3 with the FGMEMBERS copies of the seven aircraft; not yet flown on the board's 2024.1.7 aircraft.
- Fleet aircraft still without a checklist of their own: Cosmic Citabria, Decathlon, AT-502B, AT-802, Cabri G2; R44 not checked. The Seminole NXi uses the Seneca II's. The MGA Archer and Arrow use the PA28 package's Warrior list, the PA44-180 the Seneca II's.
- Many feature branches remain on the remote (for example `ag-round4`, `f22-round`, `supersonic`, `cockpits-r5`); which are still needed is not recorded **(inferred: several are merged or superseded)**.

- Sky round 2 (PR #23, merged 2026-12-17, with NOAA winds aloft): satellites and the high-altitude globe tested on the cloud bench only; board check (2 minutes, through `fgfs-mga`, at night with live elements) still to do. NOAA winds aloft added on the same branch, tested on the cloud bench with saved made-up bulletins only (aviationweather.gov is not reachable from the sandbox); the live fetch is first tried on the board. Fly-through clouds from the same package are not started. Daylight stars need a SimGear patch.

- Board steps after the 2026-12-17 merge (2 minutes each, always through `fgfs-mga`): pull `main` in `~/builds/fgfs-mga-repo` and run `bash install.sh`, then the per-package checks above (FDLAS Ctrl-L, checklists Ctrl-K and `--pilot`, Seminole NXi with Ctrl-Y and Ctrl-E, Cabri and liveries after their installers, night sky, `--lesson warrior-pattern`). Rebuilds still to do on the board: the launcher Demos/Test sound patch (FlightGear rebuild) and libaax from `aeonwave/aeonwave-fixed-build.sh`.

## Board notes
- The board clone at `~/builds/fgfs-mga-repo` may carry local commits that are not on `main`; push other work from a worktree based on `origin/main`.
