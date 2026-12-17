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
## 2026-12-17: the two-engine strip goes on a new Seminole NXi variant, not on MGA's G500 Seminole
MGA's Seminole G500 stand-in fills the old six-pack hole; there is no room for an engine strip beside it without changing the panel the students actually fly. Piper's current factory Seminole has a G1000 NXi with the engine strip on the MFD, so `seminole-nxi` uses FlightGear's FG1000 PFD and MFD the way that airplane does, and `seminole` stays as it was.

## 2026-12-17: the twin strip takes the stock publisher's place and drops its fuel totalizer
The stock FG1000 publisher sends one engine and its fuel page subtracts engine 0's flow from every tank. The twin publisher sends one record per engine and reads each wing tank's own level, which is what the airplane's senders show. Only one engine feed runs at a time (the stock one is stopped), and the page ignores any one-engine record.

## 2026-12-17: no colour band without a published limit
The strip colours only limits from the engine's published numbers (Lycoming O-360). Manifold pressure, EGT and bus volts have no band, rather than an invented one.

## 2026-12-17: the in-sim radar uses the Python reference's maths and only instructor cells
`mga-wxradar` ports `aircraft/weather/radar.py` line by line and is checked against it gate by gate, so the cockpit picture and the training reference agree. It never turns FlightGear's clouds or `rain-norm` into echoes (same rule as the reference), says SIMULATED on every screen, and is a window, because most MGA trainers have no onboard radar.

## 2026-12-17: Garmin families are layout and capability profiles, not copied screens
G3000-, G2000- and AXIS-style entries in Panel Studio describe what each family does, with the public pages they come from, so a cockpit can be checked (for example AXIS has no onboard radar). No Garmin software, artwork or trade dress is copied, and the FG1000 is not called a real G1000 NXi.

## Standing rules for this repo
- Test before pushing; never push untested work.
- Fix the aircraft, not FlightGear's world; keep real quirks.
- The generated installer must match its source (`launcher/build.sh`).
