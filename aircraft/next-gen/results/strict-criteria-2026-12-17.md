# Strict top-speed and takeoff criteria: full-fleet rerun, 2026-12-17

Run: `python3 tools/tests.py OUTDIR <jet>` for all eleven, branch `test/strict-jet-criteria`, models built from
unchanged `build.py` (`COSMIC_COCKPIT=0 COSMIC_SUPERSONIC=0`). Environment: cloud container, Python 3.13.18,
jsbsim 1.3.3 (same as CI), numpy 2.5.3 (CI pins 2.4.6). Every measured value matches the 2026-12-13 hosted CI
run 49176274163 to the printed precision; only the verdicts changed. Full output: `strict-2026-12-17/`.
Evidence class: standalone JSBSim. Not FlightGear runtime, not ROCK 5B+ hardware.

## Speed checks against published figures

| Jet | Check | Measured | Published figure | Verdict | Miss |
|---|---|---|---|---|---|
| SR-72 | scramjet run, 80,000 ft | no steady window; peak Mach 6.92 | Mach 6 (Lockheed Martin 2013), band 5.5-6.5 | FAIL | peak 0.42 above band, 15 % over Mach 6; still accelerating |
| X-59 | design cruise, 55,000 ft | trim does not converge at Mach 1.42 | Mach 1.4 (NASA), band 1.35-1.45 | FAIL | no result; trim fails (old check passed without checking trim) |
| F-47 | top speed, 40,000 ft | steady Mach 2.319 | over Mach 2 (USAF graphic), minimum only | PASS | 15.9 % over the minimum; upper end uncharacterized |
| Fury | top speed, 25,000 ft | steady Mach 0.937 | up to around Mach 0.95 (Blue Force target), band 0.931-0.969 | PASS | -1.4 % |
| B-21 | top speed, 40,000 ft | steady Mach 0.883 | none found | BLOCKED | +3.9 % vs model target 0.85 |
| F/A-XX | top speed, 40,000 ft | steady Mach 2.203 | none found | BLOCKED | +22.4 % vs model target 1.80 |
| YFQ-42A | top speed, 30,000 ft | steady Mach 0.943 | none found | BLOCKED | +4.7 % vs model target 0.90 |
| Vectis | top speed, 30,000 ft | steady Mach 0.871 | none found | BLOCKED | -1.0 % vs model target 0.88 |
| X-57 | top speed, 8,000 ft | steady Mach 0.271 | none found | BLOCKED | +17.9 % vs model target 0.23 |
| X-66A | top speed, 35,000 ft | steady Mach 0.858 | none found | BLOCKED | +4.6 % vs model target 0.82 |
| RQ-180 | top-speed start trim, 40,000 ft | trim does not converge | none found | trim FAIL, speed BLOCKED | |
| SR-72 | top-speed start trim (turbines), 60,000 ft | trim does not converge | none found | trim FAIL, speed BLOCKED | |
| X-59 | top-speed start trim, 45,000 ft | trim does not converge | none found | trim FAIL, speed BLOCKED | |

## Takeoff

Takeoff clearance PASS for all eleven (no non-wheel contact, no liftoff before rotation speed, attitude 0-25 deg,
at least 100 ft climb in 15 s). Takeoff performance BLOCKED for all eleven: no liftoff speed or ground roll has
been published. Liftoff past each model's own rotation speed, for information only: F-47 +42 kt, F/A-XX +36 kt,
Fury +28 kt, SR-72 +19 kt, YFQ-42A +17 kt, X-59 +16 kt, X-57 +10 kt, Vectis +9 kt, X-66A +9 kt, RQ-180 +8 kt,
B-21 +7 kt. The X-57 lifts off at 68 kt, above NASA's published 58 kt stall speed.

## Unchanged by this round (outside its scope)

- Cruise stabilized window fails: RQ-180, SR-72, X-59, X-66A. Cruise acceptance still uses an absolute 0.03 Mach
  band around each model's own target; it should get the same published-figure treatment.
- Service-ceiling trim fails: F/A-XX, X-59. Ceiling is BLOCKED elsewhere (no sourced band); the Fury's 50,000 ft
  design target (same TWZ source) could be wired in next.
- Carrier catapult and wire capture stay BLOCKED until tested in FlightGear.
- F-22 (separate `f22/tools/fdm_tests.py`, CI on `fdlas-phase1`): 14 of 15 pass; the in-air start at 3,000 ft,
  Mach 1.15 fails trim. Its top-speed checks still use peak Mach and one-sided limits.

No aircraft model was changed. The planes are fixed in other work packages.
