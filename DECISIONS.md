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

## 2026-12-17: satellites run SGP4 in the sim, not precomputed
Positions are computed in Nasal from the elements every frame for the points drawn, so any sim date or time warp near the element epoch works without the launcher knowing the flight's time. SGP4 is the model the TLEs are fitted with; a simpler Kepler orbit would drift kilometres in hours.

## 2026-12-17: satellite points sit inside the visibility
FlightGear left out models past about the visibility on the bench, so a point is placed on the true line of sight at 40 % of the visibility (1 to 30 km). The direction is exact; clouds closer than the point hide it, terrain or cloud beyond it does not.

## 2026-12-17: the high-altitude Earth uses Earthview's globe, not a new one
FlightGear already ships a textured Earth (Earthview). fgfs-mga places it the same way but uses the mean Earth radius for the scale and changes no weather; its own copy of the planet effect keeps Earthview unchanged when someone runs it.

## 2026-12-17: daylight stars left for a SimGear patch
SimGear's stars.cxx decides star brightness from the sun's height only and hands the GPU no magnitudes, so no overlay can show stars by day; it needs a C++ change, which this sky round does not make.

## 2026-12-17: NOAA winds aloft in place of FlightGear's guess (user said yes)
With live weather FlightGear makes the upper winds by turning and scaling the METAR surface wind by fixed amounts per layer. The user said yes (thumbs-up, Dec 17) to replacing that with the National Weather Service winds aloft forecast, although it changes FlightGear's weather rather than an aircraft. Only the aloft winds change, only with live weather on and inside the forecast's own valid window, and a launcher "Winds aloft" choice is left alone; `--no-winds-aloft` gives FlightGear's guess back.

## 2026-12-17: winds aloft fill FlightGear's five aloft entries around the aircraft
FlightGear reads its aloft table once at start, so the number of entries can't grow afterwards. The five entries hold the five forecast levels around the aircraft's altitude and move as it climbs or descends; between two forecast levels FlightGear interpolates linearly, which is how the forecast is read anyway. Stations: the nearest three within 250 nm, inverse distance squared on the wind vector. FlightGear's own rate limit on wind changes (0.5 ft/s per second per component, `Environment/interpolator.xml`) still smooths what the aircraft feels.

## Standing rules for this repo
- Test before pushing; never push untested work.
- Fix the aircraft, not FlightGear's world; keep real quirks.
- The generated installer must match its source (`launcher/build.sh`).
