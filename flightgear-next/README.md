# FlightGear next on the board (`fgfs-mga --next`)

Plain FlightGear next, FlightGear's development branch with the new HDR renderer, built next to your 2024.1.x builds.
Those builds and their FGData stay as they are. `fgfs-mga --next` flies it. Without `--next`, everything flies as before.

What it is now: upstream FlightGear next at the commits in `UPSTREAM.txt`, plus one FGData fix from
`../gpu-gl/fgdata-next-hdr-256-invocations.patch` (two HDR compute shaders use 256 threads per group, the Mali's limit).
The MGA add-ons, launcher pages, sky overlay and sound patches are **not** in it yet. They are 2024.1 code and get
ported once next flies well on the board. `fgfs-mga --next` loads no add-ons and flies the UFO unless you name an aircraft.

The Mali's driver (Panfrost, Mesa 25.0.7) says OpenGL 3.1, and FlightGear next asks for 4.3 or 4.1. With `--next`, fgfs-mga
tells Mesa to offer 4.3 core with compute shaders (`NEXT_RAISE_GL=1` in the config, set it to 0 to turn this off). On the
board, the 2-minute GPU check compiled and linked 65 of FGData next's shader programs this way. The ones that failed are
the geometry-shader fallback and World Scenery 3.0's tessellation, which the Mali driver doesn't have. See `../gpu-gl/README.md`.

## Board steps
One paste: pull, update the launcher (backs up what it replaces) and build. Nothing is installed system-wide and no sudo is
used. If packages are missing, the build stops and prints the one `sudo apt install` line to run first.
```
cd ~/builds/fgfs-mga-repo && git pull --ff-only && bash install.sh && bash flightgear-next/build-next.sh
```
The build writes nothing to the screen while it runs. Follow it with `tail -3 ~/builds/fg-next/status` until it says `ALL DONE`.
The full log is in `~/builds/fg-next/build.log`. It needs about 10 GB free. If a stage fails, run the same command again:
finished parts are kept. FlightGear's own test suite is off in this build: one upstream test file
(`test_positionedQueryNasal.cxx`) does not compile with the board's gcc 12.

Then the 2-minute check, through fgfs-mga as always:
```
fgfs-mga --next --fps
```

## Files
| File | What |
|---|---|
| `UPSTREAM.txt` | the pinned commits: FlightGear's OpenSceneGraph fork, SimGear, FlightGear and FGData (all branch next) |
| `build-next.sh` | stages `deps osg sg fg data` (default all, in order) into `~/builds/fg-next/` (`src/`, `prefix/`, `fgdata/`); `NEXT_WORK`, `JOBS`, `NEXT_FLAGS` override |

## Undo
`rm -r ~/builds/fg-next` removes the build and its FGData. The launcher's `--next` option then says the build is missing,
and every other launch is unchanged.
