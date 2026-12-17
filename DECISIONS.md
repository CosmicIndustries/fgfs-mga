# Decisions

## 2026-12-13: land the audit work through pull requests
PRs #12, #13 and #14 were reviewed on audit branches and merged together, rather than committing directly to `main`. PR #14 describes merge as gated on static analysis and hardware/runtime verification.

## 2026-12-13: keep experimental world-scenery work off `main`
Elevation-fusion and resource-scaling documents were reverted from `main` on the same day they landed, so that `main` holds only tested world-scenery code **(inferred from the revert commit messages)**.

## 2026-12-13: fix aircraft with aircraft-specific configuration
PR #15 targets the F-22 startup flip and Archer roll response with per-aircraft configuration (for example disabling automatic startup trim on the F-22) instead of global control gains.

## 2026-12-17: write checklists from the type's handbook, and fail safe on wiring
Seven fleet aircraft ship no checklist, so theirs are written from the operating handbook named in each file (R22 POH Section 4; R182 POH via a club checklist; PA-18-150 Information Manual; Lycoming IO-540 operator's manual for the Zlin). For the 337, Dromader and Ag-Cat no flight manual was available: those files say so and give green-arc wording instead of numbers that couldn't be sourced. Ties name the properties of one version of each model; the board's copies may be newer, so a tie to a missing property is dropped at run time and logged instead of leaving a line stuck amber, or green because a missing switch reads as off.

## 2026-12-17: the student's name goes in the Logbook's callsign field
The Logbook (v2.1.0) records `/sim/multiplay/callsign` with each flight and offers it as a column and a filter; it has no separate pilot field. `fgfs-mga --pilot NAME` sets the callsign rather than patching the Logbook. Trade-off: ATC add-ons say that name and multiplayer shows its first 7 characters; a `--callsign` given by hand still wins.

## 2026-12-17: Demos page closes the launcher before the demo flies
The launcher window is itself an `fgfs` process. Starting a demo beside it would run two FlightGears on the ROCK 5B+, which has frozen the board before, so the Demos page starts `fgfs-mga demo` detached and then quits the launcher. A dry run (`--dry-run`) goes first so a missing jet or carrier add-on is reported in the window instead of failing after it has closed. Inside a running flight (in-app launcher) the page refuses rather than start a second sim.

## 2026-12-17: the sound test checks the system path, not the sim's audio build
`fgfs-mga sound-test` plays a chime through PipeWire/PulseAudio on the output a flight uses, with the flight's routing and codec unmute. It tells apart "speakers or output broken" from "the sim's sound build is silent"; for the second it points to `fgfs-mga aeonwave-test`. It reports a muted or quiet output but does not change the desktop's volume.

## 2026-12-17: launcher additions as a stand-alone patch
The Demos page and Test sound button ship as `flightgear-launcher-demos-sound-test.patch` on top of the big MGA patch, like the carrier-search patch, so the board's already-patched source tree can take them with `patch -p1` and an incremental rebuild.

## Standing rules for this repo
- Test before pushing; never push untested work.
- Fix the aircraft, not FlightGear's world; keep real quirks.
- The generated installer must match its source (`launcher/build.sh`).
