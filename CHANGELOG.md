# Changelog

_Started 2026-12-16 under the Mandatory Change Documentation Protocol. Entries before that date were reconstructed from the git history and pull requests; anything marked **(inferred)** was not stated in a commit or PR and should be checked._

## 2026-12-17
Cloud test bench (Mandatory Change Documentation Protocol record). Rollback point before this work: `82f0353`.
- New `tests/bench/`: `setup-fg-bench.sh` builds a headless FlightGear 2024.1.7 off the board (Ubuntu 24.04, under `~/fgbench`): SimGear `c903a7b` and FlightGear `7241807` (the commits in `flightgear-2024.1.7/UPSTREAM.txt`) with the board's patch stack (`simgear-mga-on-2024.1.7`, `simgear-sky-sun-color`, `flightgear-mga-on-2024.1.7` + `flightgear-new-files.tgz`, `flightgear-sky-sun-moon-distance`, `flightgear-sky-texture-path`, `flightgear-launcher-carrier-search`), the repo's `fg-openal-init.cmake` options, official fgdata 2024.1.7 (SHA-256 checked by `install-fgdata-safe.sh`), FGAddon PA28 r21935 with `pa28-realism.py` and `pa28-gauges.py`, and a fake home laid out like the board's. Patches not yet built on the board (the Demos/Test sound patch) stay out unless `EXTRA_PATCHES` names them.
- `fly-pattern.sh` flies one left-hand pattern through `launcher/src/fgfs-mga` on a virtual screen with the test-only `bench-pattern` add-on (normal engine start, stick/rudder/throttle/flaps/brakes only) and records a per-frame CSV, a summary XML, a plot and the FlightGear log. `plot-pattern.py` draws a recording.
- New `.github/workflows/bench-checks.yml`: static checks only (shell syntax, shellcheck, Python compile, add-on XML, the patch list and upstream commits). The flight itself needs the 15-minute build and is not in CI.
- Tests: two full patterns at PHNL 08L (Warrior, about 6 min 15 s each): takeoff roll 20 s, climb about 720 fpm at 79 KIAS, downwind 90 KIAS within about 80 ft of 1000 ft AGL, touchdown 52 KIAS and 300 fpm, 1 m from the centreline. A second bench built from nothing by `setup-fg-bench.sh` (13 minutes on 4 cores) flew the same pattern through this checkout's launcher 1.4.0 with the same phase times to 0.1 s.
Sound round (branch `sound-fixes-neon-horn`, draft PR; Mandatory Change Documentation Protocol record). Rollback point: `82f0353`.
- AeonWave, new `aeonwave/aeonwave-neon64-fix.py` (applied by `aeonwave-fixed-build.sh` after the earlier fixes): `batch_atanps` scaled its input by MUL*2/pi instead of IMUL and its vector atan had the range masks backwards (rewritten to match the C atan); `batch_fmul_value` multiplied the last 1-7 samples by themselves; `aax_generate_waveform` skipped a block of 8 harmonics unless both halves were non-zero, so square and triangle waves lost every harmonic above the 8th (`&&` -> `||`); `arch3d_neon64.c` length/dot helpers returned float, now double (1.3 m error on Earth-sized positions in the sound path test). None is the cause of FlightGear's silence; the fmadd fix from 2026-11-21 was.
- AeonWave, new `aeonwave/aeonwave-signal-fix.py`: `_aaxSignalWaitTimed` returned false when the wake-up came before the wait, so the mixer thread quit (sound cut out for good, then FlightGear froze in the next `AAX_UPDATE`). This was on the board since 2026-11-21 (lib d0f94343) but not in the repo.
- Not a bug: the commented-out `float64x4_t` line in AeonWave `base/geometry.h` is upstream's own (commit `d0e042ff`); the ARM64 code uses `float64x2_t[2]` and the only user of the commented field is inside `#if 0`.
- New `aeonwave/tests/`: `testneondiff.c` (every NEON routine the ARM64 build switches on, against the C version, 31 checks), `testsignal.c`, a runner (`run-test.sh`), and `run-arm64-checks.sh` (cross-builds upstream and fixed AeonWave, runs both under qemu; the unfixed build must fail). New CI workflow `.github/workflows/aeonwave-arm64-checks.yml`. `test-fixed-build-paths.sh` checks the two new scripts.
- Arrow gear-up horn: `aircraft/real-sounds/src/make_horn.py` writes `Sounds/gear-horn.wav` (Piper horn, 90 beeps a minute per the Piper POH; 2.9 kHz tone is synthesised). `gen_sounds.py` adds a `gear-horn` entry to the Arrow's `PA28R-201-sound.xml`, playing in the cockpit while `/fdm/jsbsim/systems/gear/warning-horn` is on. `install.sh` already copies every pack WAV, so no installer change. 3 new tests in `test_audio_tools.py`; `make_horn.py` added to the audio CI compile step.
- `aeonwave/aeonwave-fixed-build.sh` now keeps the library it replaces as `libaax.so.4.0.0.before-<time>` beside the new one.
- Tests: `run-arm64-checks.sh` all passed (unfixed: neondiff and signal tests fail as expected; fixed: 31/31, signal test, upstream testarch2d/test3dmath/testmatrix/testc11threads); `test_audio_tools.py` 11 passed; `test-fixed-build-paths.sh`, `test-preserve-build-copy.sh` passed; `aeonwave-fixed-build.sh` run twice end to end in a throwaway home on x86 (all 7 fix scripts applied, library built, old library kept on the second run).
- SonarCloud findings on this branch fixed: the two new patch scripts share `aeonwave/fixlib.py`, which checks that the files they edit resolve inside the given tree; `[[ ]]` tests and named locals in the new shell scripts; `gen_sounds.sound_xml` split (`_keep_base`) with byte-identical output. The F-22 JSBSim regression and SonarCloud gate are also red on `main` (`82f0353`), so not from this branch. Not yet built or heard on the ROCK 5B+.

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
Branch `fdlas-phase1` (off `20e08ae`), not merged; waiting on a 2-minute in-sim check on the board:
- Added `launcher/addons/mga-fdlas/`: the FDLAS recorder and landing monitor add-on. It reads the property tree only and writes FDLAS v0.1 telemetry (JSON lines, Open-FOQA schema) to `~/.fgfs/Export/fdlas/`, with a `.meta.json` sidecar. Ctrl-L / FDLAS menu shows live g and rates and the last takeoff and landing. Aircraft profiles in `config/aircraft/` (`pa28.xml`, `generic.xml`).
- `install.sh`: new step installs the add-on to `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-fdlas/`.
- `launcher/src/fgfs-mga` and `launcher/src/install-body.sh`: `mga-fdlas` added to the default `ADDONS` list (and `mga-carrier-live` to the commented example, which had fallen behind); `launcher/install-fgfs-mga.sh` regenerated with `launcher/build.sh`.
- Tests: `launcher/addons/tests/test_fdlas_contract.py` (10 source checks, added to the repo-static-integrity workflow), `launcher/addons/tests/fdlas-headless-test.sh` (flies a circuit in headless FlightGear with the test-only `launcher/addons/tests/fdlas-driver/` add-on), `launcher/addons/tests/nasal-check.c` (Nasal syntax check with SimGear's parser).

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
