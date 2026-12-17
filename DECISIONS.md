# Decisions

## 2026-12-13: land the audit work through pull requests
PRs #12, #13 and #14 were reviewed on audit branches and merged together, rather than committing directly to `main`. PR #14 describes merge as gated on static analysis and hardware/runtime verification.

## 2026-12-13: keep experimental world-scenery work off `main`
Elevation-fusion and resource-scaling documents were reverted from `main` on the same day they landed, so that `main` holds only tested world-scenery code **(inferred from the revert commit messages)**.

## 2026-12-13: fix aircraft with aircraft-specific configuration
PR #15 targets the F-22 startup flip and Archer roll response with per-aircraft configuration (for example disabling automatic startup trim on the F-22) instead of global control gains.

## 2026-12-17: Demos page closes the launcher before the demo flies
The launcher window is itself an `fgfs` process. Starting a demo beside it would run two FlightGears on the ROCK 5B+, which has frozen the board before, so the Demos page starts `fgfs-mga demo` detached and then quits the launcher. A dry run (`--dry-run`) goes first so a missing jet or carrier add-on is reported in the window instead of failing after it has closed. Inside a running flight (in-app launcher) the page refuses rather than start a second sim.

## 2026-12-17: the sound test checks the system path, not the sim's audio build
`fgfs-mga sound-test` plays a chime through PipeWire/PulseAudio on the output a flight uses, with the flight's routing and codec unmute. It tells apart "speakers or output broken" from "the sim's sound build is silent"; for the second it points to `fgfs-mga aeonwave-test`. It reports a muted or quiet output but does not change the desktop's volume.

## 2026-12-17: launcher additions as a stand-alone patch
The Demos page and Test sound button ship as `flightgear-launcher-demos-sound-test.patch` on top of the big MGA patch, like the carrier-search patch, so the board's already-patched source tree can take them with `patch -p1` and an incremental rebuild.

## 2026-12-17: the cloud test bench matches the board, not main
The bench applies exactly the patches the board runs. A patch that is in the repo but not yet built on the board (today the Demos/Test sound patch) is applied only when `EXTRA_PATCHES` names it, so a green bench run means "works on what the board has", and a package testing a new patch says so.

## 2026-12-17: bench flies through fgfs-mga, the scene is not drawn
Flights start through `launcher/src/fgfs-mga` (never a hand-built `fgfs` command), with a bench config that turns off sound, stick input, sky overlay and TerraSync. The scene is not drawn (`/sim/rendering/draw-mask/*` false), which takes software rendering from about 3 to about 100 frames a second; this is rendering only, scenery still loads and the FDM sits on the same ground. The pattern add-on flies with the aircraft's own controls and starts the engine the normal way; it never sets FDM state or changes the aircraft.

## 2026-12-17: bench scenery is fgdata's
TerraSync's servers and the FGAddon SVN host were not reachable from the sandbox. The bench flies at PHNL (fgdata ships Hawaii and Iceland) and takes the PA28 from SourceForge's snapshot of FGAddon trunk r21935. KEZM needs its tile copied in.

## 2026-12-17: lessons are data files graded on published standards
Each lesson is an XML file with its phases, targets and tolerances, and every graded number carries its source (FAA-S-ACS-6C, AIM 4-3-3, MGA's 2025 Warrior checklist). Where no source gives a number (side drift, centerline offset, sink rate, downwind speed) the value is shown but not graded, or the target is the pilot's own steady value; there is no hard-landing limit, the same rule as FDLAS. A sampled item passes at 90% of the time in tolerance: that share is our setting, so a brief excursion that is corrected at once doesn't fail the item. New lessons (autorotation, cross-country, approaches) are new files plus, where needed, a new lesson type in the engine.

## 2026-12-17: one result schema for the debrief and career mode
Lessons write `mga-lesson-result/1` JSON and a one-line-per-lesson `history.jsonl`. Career mode (pay per graded flight) reads `history.jsonl` or calls `lesson_report.py --json --history`; it never needs FlightGear running. Scores are 0-100 weighted by criterion; "meets-standard" needs every graded item to pass.

## 2026-12-17: lessons read FDLAS's landing numbers instead of duplicating them
When mga-fdlas is loaded, the lesson takes sink rate, bounces, peak g and the nose-first flag from `/sim/fdlas/last-landing` for the same touchdown (within 2 s). Touchdown position, centerline and drift are lesson-specific and measured by the lesson. The two add-ons don't depend on each other.

## 2026-12-17: the pattern lesson follows the runway you take off from
The lesson's home is KEZM, but it starts on whatever runway you roll down and notes it in the result when that isn't the lesson's airport, so a lesson flown elsewhere is still graded instead of refused.

## Standing rules for this repo
- Test before pushing; never push untested work.
- Fix the aircraft, not FlightGear's world; keep real quirks.
- The generated installer must match its source (`launcher/build.sh`).

## 2026-12-17: lesson coach moved from Ctrl-E to Ctrl-D
- Why: the avionics round's flight bag (mga-efb, PR #21) also binds Ctrl-E. Ctrl-D is free in FlightGear 2024.1's keyboard.xml, the generic glider hitch keys (Ctrl-O), and every fgfs-mga add-on on open branches (E flight bag, F mothership, K checklist, L FDLAS, Y weather radar).
- Guard: `test_lessons_contract.py` lists the taken Ctrl keys and fails if another add-on in the tree binds Ctrl-D.
- Rollback: restore `<key n="5">`/Ctrl-E in `launcher/addons/mga-lessons/addon-config.xml` (and the text), or revert the commit.

## 2026-12-17: R22 autorotation lesson
- Numbers come from the R22 POH (Sec. 3, 11 May 2020: 65 KIAS, rotor 97-110%, flare about 40 ft, level about 8 ft; Sec. 2: power-off rotor 90-110%, 459-561 RPM, so 100% = 510 RPM) and FAA-S-ACS-15 (Nov 2023) PH.VI.B: airspeed +/-10 kt, rotor within limits, end within 200 ft of the point. The ACS's 200 ft is applied to the touchdown or the hover.
- The add-on still only reads the aircraft. The pilot takes the power off (key, magnetos or clutch); the lesson sees it through `/engines/engine/clutch-engaged`, the property that couples FlightGear's R22 engine to its rotor.
- Touchdown sink and attitude are shown, not graded (no hard-landing limits, same rule as FDLAS).
- Not done: an R44 lesson. FlightGear's R44 (FGAddon r21935, YASim) uses a 495 RPM rotor where the real R44's 100% is 400 RPM, and its tachometer maps RPM to needle angle, not percent, so its percent scale can't be set without flying it. Its POH numbers are known (70 KIAS, rotor 97-108%).
- The real R22 model can't be flown in the cloud from an in-air start (rotor stopped); its check is the board's 2-minute flight.

## 2026-12-17: Warrior cross-country lesson
- Route KEZM, Cochran (48A), KMCN: MGA's home field to the nearest towered airport over a landmark airport, 39 nm. Cruise 4,500 ft because the course is northwest (91.159, even thousand + 500 above 3,000 AGL).
- ACS PA.VI.A gives the numbers (3 nm, 5 min, 200 ft, 15 deg). The 15 deg is applied to track, not heading, because the lesson doesn't know the wind; the README and the file say so.
- 105 kt planned groundspeed is a planning value for the lesson, not a standard; students are told to copy the file and use their own flight log.
- Checkpoint time is the closest point within 1 nm (or abeam, or landing at the destination), so a perfect flight isn't marked early.

## 2026-12-17: Instrument approach coaching as an ILS lesson
- First approach lesson is the ILS RWY 5 at KMCN: the nearest towered airport to MGA with an ILS, and already the cross-country's destination. Every number is from the FAA chart (ILS or LOC RWY 5, Amdt 4A, 29 OCT 2026); FlightGear's nav data has the same localizer (IMCN 109.50, 3.00 deg).
- Graded on FAA-S-ACS-8C IR.VI.B.S9 and S12, as written: worst needle deflection 3/4 scale (not a time share, because the ACS says "no more than"), altitude +/-100 where the glideslope is met, airspeed +/-10 kt. "Desired airspeed" is the pilot's own, so the target is the median of what they flew in that segment.
- The lesson reads the nav radio and never tunes it: tuning and identifying is part of the task (S3), and the add-on stays read-only. The radio needs avionics power, as in the real aeroplane; the test driver turns the c172p's switches on.
- Landing or going missed at the DA depends on what the pilot sees (S13), which the lesson can't judge, so it's reported, not graded.
- Coach order: localizer, then glideslope, then speed, quiet within 1/4 scale.
- Fixed while testing: the coach's correction sentences started with a lower-case letter after a full stop ("... high. lower the nose"); they're capitalized now in every lesson.

## 2026-12-17: Panel Trainer on its own
- A `--page` option for Panel Studio (`trainer`, `garmin` and the other pages) and an `fgfs-mga trainer [garmin]` command open Panel Trainer by itself (the Dec 7 design package's "independently launchable module"). It reuses Panel Studio's window and pages instead of a second app, so there is one Panel Trainer to keep up to date.
- First held back because opening the QML needs PySide6. The user said yes (Dec 17) to installing PySide6 on the cloud computer only, nothing on the board; tested there with PySide6 6.8.3 (inside Panel Studio's `>=6.6,<6.9`).
- `fgfs-mga trainer` only runs Panel Studio's own `run.sh`. If Panel Studio's `.venv` is missing it says to run `./install.sh` there and installs nothing, because installs on the board wait for the user.
- Opening Panel Trainer first showed one QML error: the attitude-indicator canvas painted before layout with a negative size. Fixed in the canvas (size floored at 0, paint skipped at 0) rather than hidden; navigating to the page normally never showed it.
