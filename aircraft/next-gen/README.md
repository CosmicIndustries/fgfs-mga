# Next-gen round: F-22, B-21, RQ-180, F-47, SR-72, F/A-XX, YFQ-44A, YFQ-42A, Vectis, X-59, X-57, X-66A

Concept FlightGear 2024.1 models of current and next-generation military aircraft and NASA X-planes, built
December 2026 from public figures. Each one has a JSBSim flight model, standalone flight tests and the
ground-attitude (scrape) test. Each aircraft folder's README lists every number and where it came from;
anything without a source is an estimate, not manufacturer data.

| Aircraft | Folder / id | Length x span x height (m) | Flight tests (JSBSim) | First part to touch nose-up |
|---|---|---|---|---|
| B-21 Raider | `Cosmic-B21/b21` | 18.60 x 46.30 x 4.57 | 9 of 9 pass | wing trailing edge at 16.7 deg |
| RQ-180 | `Cosmic-RQ180/rq180` | 15.21 x 39.60 x 2.96 | 9 of 9 pass | wing trailing edge at 14.2 deg |
| F-47 | `Cosmic-F47/f47` | 20.35 x 14.00 x 3.52 | 9 of 9 pass | nozzles at 16.8 deg |
| SR-72 | `Cosmic-SR72/sr72` | 32.10 x 18.00 x 6.60 | 10 of 10 pass (Mach 6.93 at 80,000 ft) | aft fuselage at 13.1 deg |
| F/A-XX | `Cosmic-FAXX/faxx` | 19.60 x 14.50 x 3.51 | 9 of 9 pass | nozzles at 16.4 deg |
| YFQ-44A Fury | `Cosmic-YFQ44/fury` | 6.20 x 5.20 x 2.40 | 9 of 9 pass | nozzle at 16.9 deg |
| YFQ-42A | `Cosmic-YFQ42/yfq42` | 11.07 x 9.00 x 3.20 | 9 of 9 pass | aft fuselage at 14.0 deg |
| Vectis | `Cosmic-Vectis/vectis` | 10.43 x 11.60 x 1.86 | 9 of 9 pass | aft fuselage at 16.1 deg |
| X-59 Quesst | `Cosmic-X59/x59` | 30.40 x 9.00 x 5.84 | 10 of 10 pass (Mach 1.43 at 55,000 ft) | aft fuselage at 10.3 deg |
| X-57 Maxwell | `Cosmic-X57/x57` | 8.80 x 11.52 x 3.09 | 9 of 9 pass (battery ~32 min at 149 kt) | aft fuselage at 13.2 deg |
| X-66A | `Cosmic-X66/x66` | 46.80 x 52.00 x 10.35 | 9 of 9 pass | aft fuselage at 9.4 deg |
| F-22 Raptor | `f22/` (flight model for the FGAddon F-22) | 18.92 x 13.56 x 5.17 | 11 of 11 pass | elevator at 16.3 deg |

Each tests run trims the aircraft, flies 30 s hands-off, takes a 1 s aileron-and-rudder kick, and checks the
takeoff (rotation, runway used, nothing but wheels touching), cruise, top speed and service ceiling.

## Layout

- `built/` the eleven aircraft, ready to copy into an aircraft folder. Each has `splash.png`, its blueprint,
  set as both the loading screen and the launcher picture.
- `tools/` `build.py` (all eleven), `fdmgen.py` (JSBSim writer), `aclib.py` (AC3D helpers), `tests.py`
  (standalone flight tests, needs `pip install jsbsim`), `ground.py` (scrape test), `views.py`, `wallpaper.py`
  (the blueprint sheets, needs matplotlib).
- `results/` flight-test and ground-test output for each aircraft, ground-test plots, three-views.
- `backgrounds/` the 1920x1080 blueprint sheets (plan, side and front views with dimensions, plus the
  scrape test) and a fleet lineup to one scale. Free to use as desktop backgrounds.
- `f22/` a new JSBSim flight model (`f22-cosmic.xml`, `Engines/F119-PW-100-cosmic.xml`) for the FGAddon
  Lockheed-Martin-FA-22A-Raptor, built from JSBSim's own GPL `f22.xml`. The FGAddon flight model's four
  actuators have a zero lag, which JSBSim 1.2 and later freeze at 0, so its control surfaces never move;
  this one fixes that, the reference point and the nose-gear position. `f22/results/report.md` has the details.

## Install

    cp -rn built/* ~/.fgfs/Aircraft/

For the F-22, copy `f22/f22-cosmic.xml` and `f22/Engines/*` into the FGAddon F-22 folder and point a copy of
its `-set.xml` at `<aero>f22-cosmic</aero>`.

## Rebuild and test

    python3 tools/build.py OUTDIR                 # or name some: b21 x59 ...
    python3 tools/tests.py OUTDIR b21
    python3 tools/ground.py OUTDIR b21 b21-ground.png

## Known gaps

- None of the eleven has been flown inside FlightGear yet; they were installed on the ROCK 5B+ and pass
  xmllint, and all flight testing so far is standalone JSBSim. Control-surface travel direction is unchecked in the sim.
- RQ-180 endurance comes out about 16 h against reported figures near 24 h.
- F-47 and F/A-XX lift off above 200 kt.
- The X-66A model has no buffet limit, so it climbs to about 58,000 ft.
- Refuelling ports and carrier gear (launch bar, catapult, arresting hook) are being added; the code is in
  `build.py` behind `COSMIC_FITOUT=1` and is not tested yet, so the built aircraft do not include them.
