# Decisions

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

## 2026-12-17: FDLAS add-on here, analysis in Open-FOQA
The FlightGear recorder for FDLAS is an add-on in this repo (it runs in FlightGear and installs with `fgfs-mga`). The analysis is the `fdlas` Python package in CosmicIndustries/Open-FOQA. The add-on writes that package's v0.1 telemetry records and keeps only a small live detector for the cockpit monitor.

## 2026-12-17: the FDLAS add-on is read-only and has no hard-landing limit
It never writes aircraft properties (a contract test checks this). Landings are shown as numbers and compared only with the pilot's own landings that session.

## 2026-12-17: Ctrl-L for the landing monitor
Ctrl-K is the checklist; Ctrl-L was free in FlightGear 2020.3's keyboard.xml **(2024.1.7 not checked yet)**.

## 2026-12-17: load mga-fdlas by default
Added to the launcher's default add-on list so every flight is recorded. A `~/.config/fgfs-mga/config` with its own `ADDONS` line overrides the default and needs `mga-fdlas` added by hand.
