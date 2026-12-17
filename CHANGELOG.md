# Changelog

_Started 2026-12-16 under the Mandatory Change Documentation Protocol. Entries before that date were reconstructed from the git history and pull requests; anything marked **(inferred)** was not stated in a commit or PR and should be checked._

## 2026-12-17 (avionics round, branch `avionics-round`)
Mandatory Change Documentation Protocol record. Rollback point before this work: `c7ea0cb` (`main`).
- **Seminole two-engine strip.** New `aircraft/fleet-round/src/twin-eis/` (`CosmicTwinEIS.nas` page and controller, `CosmicTwinEISPublisher.nas`, `CosmicTwinEISConfig-PA44.nas`, `EIS-CosmicTwin.svg`), copied to `built/SenecaII/Models/Cosmic-TwinEIS/`. New variant `built/SenecaII/PA44-180-nxi-set.xml` + `Models/PA44-180-nxi.xml` + `Models/Cosmic-G500/gdu2-seminole.xml`: FG1000 PFD and MFD, radio heads and steam engine gauges hidden. `tools/round3/g500/glass.nas`: twin branch when `/cosmic/glass/eis` is `twin` (stock one-engine publisher stopped, twin publisher started, FG1000 created with the twin page). Copied to `built/PA28/Models/Cosmic-G500/glass.nas` and `built/SenecaII/Models/Cosmic-G500/glass.nas` (the SenecaII copy was older: it gains the mipmapped screens and the transponder timer, which does nothing there). MGA's `seminole` is otherwise unchanged.
- `launcher/src/fgfs-mga`: `seminole-nxi` (`pa44-nxi`) -> `SenecaII PA44-180-nxi`; default `ADDONS` gains `mga-wxradar mga-efb`; installer regenerated with `launcher/build.sh`. `tools/round3/set_schemes.py`: PA44-180-nxi gets the PA44-180 control scheme.
- **Simulated weather radar** add-on `launcher/addons/mga-wxradar` (Ctrl-Y, Radar menu): `Nasal/solver.nas` (port of `aircraft/weather/radar.py`), `Nasal/radar.nas` (Canvas PPI, range/tilt/gain/mode, practice cell, scenario loader), `tools/scenario_to_xml.py` (writes only a `.xml` inside the current folder), `scenarios/kezm-line-west` and `phnl-test-east`.
- **Flight bag** add-on `launcher/addons/mga-efb` (Ctrl-E, Flight bag menu): NEAREST, AIRPORT, NAV LOG, WEATHER, AIRCRAFT, TIMER pages; read-only.
- `install.sh` installs both add-ons to `~/.fgfs/FlightGear-2024.1-Addons-MGA/`.
- **Panel Studio 0.5.23**: `backend/cockpit_3d.py` offers variants that inherit their model path through `include` and resolves `Aircraft/<folder>/...` in any aircraft folder; new `backend/cockpit_profiles.py`, `data/display_styles.json` (analog, G1000 NXi-, G3000-, G2000-, AXIS-style, Cosmic Canvas, with sources), `tools/audit_every_aircraft.py` (its `--json` report is written only to a `.json` file inside the current folder, after a SonarCloud path finding), `tests/test_cockpit_profiles.py`. Version 0.5.22 -> 0.5.23 in `VERSION`, `main.py`, `qml/Main.qml`, `README.md`.
- Tests and tools: `aircraft/fleet-round/tools/round4/twin-eis/` (`test_twin_eis.py`, `run-cloud-test.sh`, test add-on), `launcher/addons/tests/` (`test_wxradar_efb_contract.py`, `wxradar_xcheck.py`, test add-ons `wxradar-xcheck` and `efb-check`, `nasal-check.c`), new workflow `.github/workflows/avionics-checks.yml`. Docs: fleet `README.md`, `docs/MIGRATION-RADAR.md`, add-on READMEs.
- Test results (cloud, Ubuntu 24.04, FlightGear 2020.3.18 apt build, Xvfb; FGAddon SenecaII of 2019 for the airframe): twin strip reads each engine on its own and follows a right-engine mixture cut; radar Nasal solver matches radar.py on 217/217 returns; flight bag draws all six pages; all three ran together in one session. `test_twin_eis.py`, `test_eis_publisher.py`, add-on contract tests, launcher `tests/test.sh` (162 checks) and 29 Panel Studio backend tests pass. Not yet run on the ROCK 5B+ with 2024.1.7.
- Retest on the cloud bench's FlightGear 2024.1.7 (the board's commits and patch stack, `tests/bench/`), launched through `launcher/src/fgfs-mga seminole-nxi fast` (2026-12-17 13:55-14:15 UTC): `Cosmic glass: FG1000 PFD and MFD running`; the strip read 1506/1497 RPM, then 0 RPM, 0.0 gph, oil 0 (red) and 29.9 in MAP on the right after the right mixture cut, left unchanged; radar Nasal matched radar.py on 217 of 217 returns and drew the PHNL scenario (3 cells); the flight bag drew all six pages. No Nasal errors from the new code.
- Found on 2024.1.7, not changed: when `Aircraft/SenecaII/PA44-180-sound.xml` is missing (it comes from `aircraft/real-sounds/install.sh`), FlightGear 2024.1 opens an Error Report window over the cockpit for both `seminole` and `seminole-nxi`; the 2019 SenecaII's own `SenecaII-Sound.xml` also trips it (nodes without `<property>` or `<condition>`). The bench used an empty stand-in file.
- Found, not changed: in the cloud setup the Seminole flight model (`seminole` and `seminole-nxi`) goes to NaN about 14 s after an in-air start at 4,000 ft, 120 kt.

## 2026-12-17
Cloud test bench (Mandatory Change Documentation Protocol record). Rollback point before this work: `82f0353`.
- New `tests/bench/`: `setup-fg-bench.sh` builds a headless FlightGear 2024.1.7 off the board (Ubuntu 24.04, under `~/fgbench`): SimGear `c903a7b` and FlightGear `7241807` (the commits in `flightgear-2024.1.7/UPSTREAM.txt`) with the board's patch stack (`simgear-mga-on-2024.1.7`, `simgear-sky-sun-color`, `flightgear-mga-on-2024.1.7` + `flightgear-new-files.tgz`, `flightgear-sky-sun-moon-distance`, `flightgear-sky-texture-path`, `flightgear-launcher-carrier-search`), the repo's `fg-openal-init.cmake` options, official fgdata 2024.1.7 (SHA-256 checked by `install-fgdata-safe.sh`), FGAddon PA28 r21935 with `pa28-realism.py` and `pa28-gauges.py`, and a fake home laid out like the board's. Patches not yet built on the board (the Demos/Test sound patch) stay out unless `EXTRA_PATCHES` names them.
- `fly-pattern.sh` flies one left-hand pattern through `launcher/src/fgfs-mga` on a virtual screen with the test-only `bench-pattern` add-on (normal engine start, stick/rudder/throttle/flaps/brakes only) and records a per-frame CSV, a summary XML, a plot and the FlightGear log. `plot-pattern.py` draws a recording.
- New `.github/workflows/bench-checks.yml`: static checks only (shell syntax, shellcheck, Python compile, add-on XML, the patch list and upstream commits). The flight itself needs the 15-minute build and is not in CI.
- Tests: two full patterns at PHNL 08L (Warrior, about 6 min 15 s each): takeoff roll 20 s, climb about 720 fpm at 79 KIAS, downwind 90 KIAS within about 80 ft of 1000 ft AGL, touchdown 52 KIAS and 300 fpm, 1 m from the centreline. A second bench built from nothing by `setup-fg-bench.sh` (13 minutes on 4 cores) flew the same pattern through this checkout's launcher 1.4.0 with the same phase times to 0.1 s.
Launcher round (Mandatory Change Documentation Protocol record). Rollback point before this work: `20e08ae`.
- Merged branch `panel-studio-v0.5.5` (head `2a83247`, Panel Studio 0.5.22) into `main`: new `panel-studio/` folder only, 39 files, no conflicts. Tests: `panel-studio/tests` 33 passed (PySide6 6.8.3 offscreen); `qml/Main.qml` loads with no QML warnings.
- `launcher/src/fgfs-mga` 1.3.0 -> 1.4.0:
  - New `fgfs-mga sound-test [-n]` (also `test-sound`): plays a 1.5 s chime (left, right, then both; 48 kHz stereo, cached at `~/.cache/fgfs-mga/sound-test.wav`) on the output a flight uses (same virtual-surround skip, frozen-output reset and ES8316 unmute), then names the output and warns if it is muted or below 15 % volume. Players: `pw-play`, then `paplay`, then `aplay`.
  - The ES8316 unmute block moved into `unmute_codec()`/`codec_card()` so the flight and the sound test share it (same `amixer` commands as before).
  - `--help` now prints the whole comment block; it stopped at line 63 and left out `--weather-in` through the config note.
  - `launcher/install-fgfs-mga.sh` regenerated with `launcher/build.sh`.
- New `flightgear-2024.1.7/flightgear-launcher-demos-sound-test.patch` (applied after the MGA patch, `patch -p1`): a **Demos** page in the launcher window (catapult, trap and walker, one button per jet; it dry-runs `fgfs-mga demo NAME JET --dry-run`, then starts the demo detached and closes the launcher, or shows fgfs-mga's reason and starts nothing) and a **Test sound** button (Settings > Sound, and a Sound check panel on the Controls page) that runs `fgfs-mga sound-test`. Files: `src/GUI/LauncherController.{cxx,hxx}`, `qml/Demos.qml` (new), `qml/SoundTest.qml` (new), `qml/Controls.qml`, `qml/Launcher.qml`, `qml/Settings.qml`, `resources.qrc`.
- New `flightgear-2024.1.7/tests/launcher_pages_harness.py`: loads and clicks the new pages in a mock launcher (not in CI; needs PySide6 and a patched source tree).
- Tests: `launcher/tests/test.sh` 163 checks passed (16 new); `fglauncher` built against FlightGear 2024.1.7 + MGA patches with Qt 6.4.2 on Ubuntu 24.04 x86_64; harness 12 checks passed, no QML warnings. Not yet run on the ROCK 5B+.

## 2026-12-16
- Added CHANGELOG.md, SYSTEM_STATE.md, DECISIONS.md and ROLLBACK.md (documentation only, no code changed).

## 2026-12-13
- Merged PR #12 (`audit/nextgen-aero-regressions`, squash commit `5b2ed52`): corrected generated lift-coefficient tables and expanded standalone JSBSim validation across the 11 concept-aircraft parameter sets.
- Merged PR #13 (`audit/repo-wide-hardening`, squash commit `dbc44c9`): launcher, installer, aircraft asset and engineering-tool hardening; explicit airport vs coordinate vs carrier start handling.
- Merged PR #14 (`audit/fix-carrier-demo-ci`, squash commit `bc5e8eb`): consolidated launcher, fleet safety, avionics, weather and wildlife work.
- Direct commits on `main` after the merges (`04be6db`..`603ec5f`): launcher keeps separate latitude/longitude options; F-22 pitch-trim diagnostics and a stick-lag bypass during suspended trim integration; world-scenery curvature-aware global/AOI tile planner with tests and CI; direct LiDAR/GEDI above-ground canopy heights preserved.
- Several elevation-fusion and resource-scaling files were added and then reverted off `main` the same day (`3a6952d`, `8aec237`, `3a57cbf`).
- Opened draft PR #15 (`fix/f22-archer-control-response`): F-22 startup flip and Archer lateral response.
- Opened draft PR #16 (`feature/forest-lod-flightgear-export`): forest canopy LODs exported as FlightGear scenery objects.

## 2026-12-12
- `9a0e646`: EnGen engine sound analyzer, EnGen v0 and the SimGine design under `engen/`.
- `1739d38`: merged the board's local development line into `main`, which brought in the Skymaster universal-joint (337) commits from 2026-12-05.

## 2026-12-10
- `e21dff0`: carrier respawn finds USS Nimitz; launcher keeps the last two flight logs. This is the "Dec 11 checkpoint" referred to in planning notes.
