# Cloud test bench

A headless FlightGear 2024.1.7 that matches the ROCK 5B+ build, for testing fgfs-mga changes off the board.
It builds SimGear and FlightGear from the same upstream commits as `flightgear-2024.1.7/UPSTREAM.txt`, with the
same patch stack, then flies through the real `launcher/src/fgfs-mga` on a virtual screen.

Never run it on the board. It is for cloud sessions and CI runners (Ubuntu 24.04, sudo, about 8 GB of disk).

## Set up (once, about 15 minutes on 4 cores)

```bash
bash tests/bench/setup-fg-bench.sh
```

Everything goes under `~/fgbench` (set `BENCH=` to change it). Steps can be run alone:
`deps sources patch simgear flightgear fgdata pa28 home`. Re-running skips what is already there.

## Fly the test pattern (about 7 minutes)

```bash
bash tests/bench/fly-pattern.sh my-run
```

The `bench-pattern` add-on starts the Warrior's engine the normal way (master, alternator, fuel pump, primer,
key to START then BOTH), then flies a left-hand pattern with stick, rudder, throttle, flaps and brakes only:
takeoff, climb at Vy 79 KIAS, crosswind at 700 ft AGL, downwind at 1000 ft AGL and 90 KIAS, flaps 10 abeam the
threshold, base at 80 KIAS with flaps 25, final at 70 KIAS with full flaps on a 3 degree path, flare, rollout,
brakes, stop. Then it quits FlightGear. It never changes the aircraft, the FDM state or FlightGear's world.

Results in `~/fgbench/home/.fgfs/Export/bench/`:

| File | What |
| --- | --- |
| `RUN.csv` | one row per frame: time, phase, position, height, airspeed, attitude, climb rate, throttle, flaps, distance along and across the runway, weight on wheels, rpm |
| `RUN-summary.xml` | settings, touchdown (sink rate, airspeed, where on the runway), stop point, result |
| `RUN-plot.png` | ground track, and height and airspeed over time |
| `RUN.fgfs.log` | FlightGear's log for the flight |

The script exits 0 only when the pattern is completed (`result` = `pattern-complete`).

Options: `AIRPORT`, `RUNWAY`, `AIRCRAFT` (any fgfs-mga aircraft word), `DRAW=1` to draw the scene (slow), and
pattern settings after `--`, e.g. `bash tests/bench/fly-pattern.sh slow -- --prop:/sim/bench/approach-kt=65`.
The pattern speeds default to the PA-28-161 book numbers; set them for another aircraft.

## Using it from another package

- Test a launcher change: edit `launcher/src/fgfs-mga` in this checkout and fly; `fly-pattern.sh` uses the
  launcher next to it.
- Test an add-on: install it under `~/fgbench/home/.fgfs/Addons` or pass `--addons "bench-pattern-path yours"`
  in the words after the run name.
- Test a FlightGear patch that the board has not built yet:
  `EXTRA_PATCHES="flightgear-launcher-demos-sound-test.patch" bash tests/bench/setup-fg-bench.sh patch flightgear`
  in a fresh `BENCH` (patch only applies once per tree).
- Test an aircraft: copy it into `~/fgbench/home/.fgfs/Aircraft/` and fly with `AIRCRAFT=`.
- Read a recording: the CSV is plain; `plot-pattern.py RUN.csv OUT.png` draws it again.

## How it differs from the board

- OpenAL build only, flown with `--disable-sound`. The AeonWave build needs the board's aarch64 `libaax`.
- Sentry crash reporting and VR are off here (no Sentry SDK or OpenXR on the runner). Neither changes the sim.
- x86_64 runners use the compiler's default tuning, not the board's `-march=armv8.2-a` flags.
- Scenery: only what fgdata 2024.1.7 ships (Hawaii and Iceland), so the default field is PHNL runway 08L, not
  KEZM. TerraSync's servers are not reachable from every sandbox; copy a tile into
  `~/fgbench/home/.fgfs/TerraSync` (for KEZM: `Terrain/w090n30/w083n32` and `Objects/w090n30/w083n32`) to fly
  at home.
- The scene is not drawn by default (`/sim/rendering/draw-mask/*` false), which takes the virtual screen from
  about 3 to about 100 frames a second. Scenery still loads and the FDM sits on the same ground.
- The PA28 is FGAddon trunk r21935 with `launcher/aircraft/pa28-realism.py` and `pa28-gauges.py` applied, as on
  the board. If the board's copy is a different revision, set `PA28_REV`.

## Test record

2026-12-17, Ubuntu 24.04 x86_64, 4 cores: setup from nothing took 13 minutes. Warrior at PHNL 08L, three full patterns through fgfs-mga (two benches), about
6 minutes 15 seconds each. Takeoff roll 20 s to 55 KIAS, liftoff 355 m from the start, climb about 720 fpm at
79 KIAS, downwind 90 KIAS within about 80 ft of 1000 ft AGL, touchdown at 52 KIAS and 300 fpm, 1 m from the
centreline (second run), stopped 290 m later. The path wobble on final (a small level-off near 150 ft) is the
script's simple power-for-path loop, not the aircraft.

## Helicopters (`tests/bench/heli/`)

YASim helicopters need a steady frame rate: with the full picture this bench draws about 4 frames per second, and
at that rate the R22 and Cabri break up at lift-off. Start them with the pilot add-on, then turn the view to the
sky and stop drawing models, clouds and the aircraft (27 to 35 fps on 4 cores). Don't hide the terrain with its
draw-mask: the gear loses the ground and the flight model goes NaN.

```bash
fgfs-mga r22 --input off -- --addon="$PWD/tests/bench/heli/pilot-addon" --telnet=5401   # or: cabri
# once loaded, over telnet: set /sim/current-view/pitch-offset-deg 89, and false for
# /sim/rendering/draw-mask/models, /clouds and /aircraft
python3 -I tests/bench/heli/release_check.py 5401 "$FG_HOME"
```

The add-on (`/bench/*` properties) is a simple pilot model run every frame: attitude and ground speed with the
cyclic, heading with the pedals, height with the collective; it logs one row per frame to the file named in
`/bench/file` (inside `$FG_HOME/Export`). `release_check.py` starts the engine, lets it lift off and hover for
40 s, then centres the stick and lets go of the cyclic for 10 s, which is what a spring-centred joystick does when
the pilot relaxes. It prints the hover cyclic and PASS when roll and pitch move less than 15 deg in the next 3 s.
On 2026-12-23: R22 with the launcher's hover trim 2 and 2 deg, without it 71 and 22 deg (rolled over); Cabri 2 and 3.
