# Decisions

## 2026-12-17: next-gen jet tests judge against published figures only
The second-pass audit found top-speed and takeoff tests that passed against each model's own target. From now on a speed or takeoff test passes or fails only against a figure published by the maker, operator or a named reporter quoting them (kept in `aircraft/next-gen/tools/references.py`); otherwise it is BLOCKED (UNCHARACTERIZED). Band width is half the figure's last published digit or +/-2 %, whichever is larger, fixed before rerunning. Failing aircraft are reported, not changed, in this round (other work packages fix the planes). Alternatives rejected: keeping a fixed +/-0.05 Mach band (too wide for slow aircraft, about +/-22 % for the X-57) and inventing takeoff bands from each model's rotation speed (not source-backed).

## 2026-12-13: land the audit work through pull requests
PRs #12, #13 and #14 were reviewed on audit branches and merged together, rather than committing directly to `main`. PR #14 describes merge as gated on static analysis and hardware/runtime verification.

## 2026-12-13: keep experimental world-scenery work off `main`
Elevation-fusion and resource-scaling documents were reverted from `main` on the same day they landed, so that `main` holds only tested world-scenery code **(inferred from the revert commit messages)**.

## 2026-12-13: fix aircraft with aircraft-specific configuration
PR #15 targets the F-22 startup flip and Archer roll response with per-aircraft configuration (for example disabling automatic startup trim on the F-22) instead of global control gains.

## Standing rules for this repo
- Test before pushing; never push untested work.
- Fix the aircraft, not FlightGear's world; keep real quirks.
- The generated installer must match its source (`launcher/build.sh`).
