# Changelog

_Started 2026-12-16 under the Mandatory Change Documentation Protocol. Entries before that date were reconstructed from the git history and pull requests; anything marked **(inferred)** was not stated in a commit or PR and should be checked._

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
