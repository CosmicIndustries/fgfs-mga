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

## 2026-12-17: Citabria flight model left as it is
The 115 hp 7ECA model flies within 5 % of AOPA's 7ECA climb, cruise and stall figures on both the board and the cloud bench. A 1997 airframe is not expected to beat a new airplane's book, so no tuning toward the book ("don't make it Disney World").

## 2026-12-17: Cabri G2 as a flight-model overlay on the R22
No Cabri 3D model exists for FlightGear. The R22 airframe with Cabri numbers (rotor, direction of rotation, fenestron, weights, power, fuel) is closer to MGA's helicopter than the plain R22, and keeps the real right-pedal-in-the-hover difference. A real Cabri exterior waits for the scan pipeline. The installer builds from the R22 on the machine instead of shipping a copied R22 file, and writes only two new files.

## 2026-12-17: registration left to each aircraft's own system
The Zlin and the c182s draw their registration from their own menus, so the MGA liveries paint none; a painted N0MGA beside the Zlin's yellow registration model looked like two registrations.

## 2026-12-17: 4x anti-aliasing on by default, property locking left on
Board measurement (2026-11-26, noon): 4x MSAA costs about 1 fps; random trees draw nothing over KEZM's photoscenery. The owner's rule is realism first, then frame rate, so 4x MSAA goes into balanced/training/high, trees and shadows into high only, and all three get switches. `SG_PROPERTY_LOCKING=0` measured about 2 % (2026-11-23) and risks crashes from threads sharing the property tree; not adopted.

## Standing rules for this repo
- Test before pushing; never push untested work.
- Fix the aircraft, not FlightGear's world; keep real quirks.
- The generated installer must match its source (`launcher/build.sh`).
