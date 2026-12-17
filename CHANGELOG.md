# Changelog

_Started 2026-12-16 under the Mandatory Change Documentation Protocol. Entries before that date were reconstructed from the git history and pull requests; anything marked **(inferred)** was not stated in a commit or PR and should be checked._

## 2026-12-17
- Next-gen jet tests (`aircraft/next-gen/tools/tests.py`) moved to published-figure criteria. New `tools/references.py` holds each published figure with source, wording and read date, plus the verdict rules; new `tools/test_references.py` (15 unit tests) covers them. Top speed and the X-59 cruise and SR-72 scramjet checks now compare a steady 60 s window mean with a published figure (two-sided band, or one-sided where only a minimum is published) and are BLOCKED where nothing is published, instead of PASS within +/-0.05 Mach of the model's own target. A failed start trim is reported as its own FAIL and blocks the speed result. Takeoff is split into a clearance check (PASS/FAIL) and a performance check against published figures (BLOCKED for all eleven: none published). The CI workflow also compiles `references.py`. No aircraft model was changed.
- Full-fleet rerun of the new tests (jsbsim 1.3.3, cloud): results in `aircraft/next-gen/results/strict-criteria-2026-12-17.md` and `results/strict-2026-12-17/`. Published-figure FAILs: SR-72 scramjet run (no steady speed, peak Mach 6.92 vs Mach 6 band 5.5-6.5) and X-59 NASA cruise (trim does not converge at Mach 1.42, 55,000 ft). PASS: F-47 (published minimum) and Fury. Top-speed trim FAIL: RQ-180, SR-72 turbines, X-59. Everything else BLOCKED for lack of published figures. Measurements identical to the 2026-12-13 CI run.
- SonarCloud fixes on PR #19 (no behaviour change): the takeoff test keys the burner label on a boolean instead of a float equality (`full == 1.0`), and `references.py` uses dict literals. Unit tests and takeoff/top runs for F-47, B-21 and X-57 rerun with identical output.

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
