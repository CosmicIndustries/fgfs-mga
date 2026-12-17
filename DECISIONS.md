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
