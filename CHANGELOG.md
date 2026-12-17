# Changelog

_Started 2026-12-16 under the Mandatory Change Documentation Protocol. Entries before that date were reconstructed from the git history and pull requests; anything marked **(inferred)** was not stated in a commit or PR and should be checked._

## 2026-12-17
- Branch `checklists-logbook` (draft PR, waits on a 2-minute board flight):
  - `launcher/addons/mga-checklist`: Ctrl-K checklists for seven fleet aircraft that had none (R22, R182 Skylane RG, PA-18-150, Zlin Z-50 LX, Cessna 337, PZL M-18 Dromader, Grumman G-164 Ag-Cat), written in `tools/authored.py` from the named handbooks and generated with `tools/make-checklist.py --authored checklists`. The fleet's "c182" is the 182S, which already had a tied checklist.
  - `mga-checklist/addon-main.nas`: ties whose property the loaded aircraft lacks are dropped 10 s after the FDM starts (or when the window first opens), logged, and counted in `/sim/mga-checklist/untied`; those lines tick by hand.
  - `make-checklist.py`: written-checklist mode; the Warrior and Seneca II files regenerate byte-identical.
  - New add-on `launcher/addons/mga-logbook` (installed to `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-logbook`, loaded before Logbook): pilot name in the Logbook's Callsign column, type tags for fleet aircraft that have none, home base property.
  - `launcher/src/fgfs-mga`: `--pilot NAME` / `PILOT=` (passes `--callsign=NAME`), `HOME_BASE=`, `fgfs-mga logbook` report (read-only SQLite), `mga-logbook` first in `ADDONS`; `--help` prints the whole header (it stopped at line 63). Installer regenerated.
  - `install.sh`: installs `mga-logbook`.
  - Tests: `launcher/tests/test.sh` +19 checks (167 pass with shellcheck); new `launcher/addons/tests/test_checklist_files.py` (9 tests) run in repo-static-integrity; new `launcher/addons/tests/checklist-sim/run.sh` (headless FlightGear: sets each tied control and checks the line goes green).
  - Headless results (FlightGear 2020.3, FGMEMBERS copies of each aircraft): R22 14/14, 182RG 43/43, Zlin 26/26, 337 35/35, Dromader 20/20, Ag-Cat 15/15, Cub 17/18 (the old J3Cub's crash logic turns the key off in a test with no scenery). mga-logbook: Zlin and 182RG filed as ga-single instead of "others", 337 ga-multi, R22 heli; callsign recorded.

## 2026-12-16
- Added CHANGELOG.md, SYSTEM_STATE.md, DECISIONS.md and ROLLBACK.md (documentation only, no code changed).

## 2026-12-13
- Merged PR #12 (`audit/nextgen-aero-regressions`, squash commit `5b2ed52`): corrected generated lift-coefficient tables and expanded standalone JSBSim validation across the 11 concept-aircraft parameter sets.
- Merged PR #13 (`audit/repo-wide-hardening`, squash commit `dbc44c9`): launcher, installer, aircraft asset and engineering-tool hardening; explicit airport vs coordinate vs carrier start handling.
- Merged PR #14 (`audit/fix-carrier-demo-ci`, squash commit `bc5e8eb`): consolidated launcher, fleet safety, avionics, weather and wildlife work.
- Direct commits on `main` after the merges (`04be6db`..`603ec5f`): launcher keeps separate latitude/longitude options; F-22 pitch-trim diagnostics and a stick-lag bypass during suspended trim integration; world-scenery curvature-aware global/AOI tile planner with tests and CI; direct LiDAR/GEDI above-ground canopy heights preserved.
- Several elevation-fusion and resource-scaling files were added and then reverted off `main` the same day (`3a6952d`, `8aec237`, `3a57cbf`).
- Opened draft PR #15 (`fix/f22-archer-control-response`): F-22 startup flip and Archer lateral response.
- Opened draft PR #16 (`feature/forest-lod-flightgear-export`): forest canopy LODs exported as FlightGear scenery objects.

## 2026-12-12
- `9a0e646`: EnGen engine sound analyzer, EnGen v0 and the SimGine design under `engen/`.
- `1739d38`: merged the board's local development line into `main`, which brought in the Skymaster universal-joint (337) commits from 2026-12-05.

## 2026-12-10
- `e21dff0`: carrier respawn finds USS Nimitz; launcher keeps the last two flight logs. This is the "Dec 11 checkpoint" referred to in planning notes.
