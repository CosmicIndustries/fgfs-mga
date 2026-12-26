# EnGen: engine sound from real recordings

Tools that read an engine's firing pattern out of a recording and rebuild the sound from it. Nothing here
changes FlightGear or the sounds in `aircraft/real-sounds/`; the tools only read those files.

| File | What it does |
|---|---|
| `engine_analyze.py` | Folds a recording at the engine's 720 degree crank cycle to find the RPM (and a slow drift), the evenness of each firing slot, and a Fourier "genome": amplitude and phase of cycle harmonics 1 to 64. Writes a JSON, a plot and resynthesised wavs (8 and 16 harmonics). |
| `engine_gen.py` | EnGen v0. Rebuilds engine sound from a genome JSON and an RPM (constant or a ramp). |
| `tests/` | Known-answer tests, run with `tests/run_tests.sh`. |
| `DESIGN.md` | The EnGen and SimGine design: SimGine (whole-powerplant physics, turbo and e-turbo) is design only. |

Needs python3 with numpy, scipy and matplotlib. No FlightGear and no board screen.

```
python3 engen/engine_analyze.py aircraft/real-sounds/Sounds/piston-cruise.wav --cyl 4 --out /tmp/engen
python3 engen/engine_gen.py /tmp/engen/piston-cruise.json --ramp 1800 2400 --secs 5 --out /tmp/engen/ramp.wav
sh engen/tests/run_tests.sh          # about 2 minutes on a desktop CPU
```

## Tests

| Test | Known answer | Result (2026-12-12) |
|---|---|---|
| `test_synthetic.py` | Synthetic 4-cylinder at 2250 rpm with cylinders at 1.0 / 0.8 / 1.15 / 0.9 | RPM to 0.0007%, slots within 0.03; also with 0.3% RPM drift |
| `test_cruise_clip.py` | The repo's Cessna 172S cruise clip, labelled 2250 rpm | 2248.5 rpm, 74.95 Hz firing, slots 1.04 / 1.09 / 1.00 / 0.86, 16 harmonics keep 99.95% |
| `test_gen.py` | EnGen renders the cruise genome, the analyzer reads it back | RPM to 0.0001%, harmonics within 1.5%, slots within 0.002; a 1800 to 2400 rpm ramp tracks within 0.16 Hz |

Limits: the analyzer loses lock with about 1.5% RPM drift across a clip (printed, not asserted), so the
start clip needs an RPM tracker. The tests show the pipeline is consistent; whether EnGen sounds like the
real aircraft at other RPMs needs run-up recordings at several RPM settings.

The cruise-clip test caught one analyzer fix: with the default 500 to 3000 rpm search, the coarse fold
picked 3000 rpm (an alias that holds only the firing harmonics). The analyzer now refines every close coarse
candidate at full resolution and keeps the best, which gives 2248.5 rpm.

## Getting EnGen into FlightGear

For the Arrow, one command on the board does it (after Board window > Update has put the real-sound
files in place), then fly with `--engen`:

    bash ~/builds/fgfs-mga-repo/engen/fg/install-engen-arrow.sh
    fgfs-mga arrow --engen

It builds the loops from `fg/genomes/io360-cruise.json`, the genome of the IO-360 cruise recording in
`aircraft/real-sounds`, so it needs numpy but not scipy. It only adds files next to the Arrow's own
(`PA28R-201-engen-sound.xml`, `Sounds/engen/`); without `--engen` the Arrow sounds as before.
`--undo` removes them. Re-run it after a Board Update so the EnGen file follows the fleet's sound file.

By hand, for another plane or genome:

FlightGear's sound system plays sample files, scaled by properties; it cannot run Python per frame. So
`fg/make_fg_pack.py` pre-renders EnGen loops at fixed RPM steps and writes a sound file that cross-fades
them on `engines/engine[n]/rpm`:

    python3 fg/make_fg_pack.py loops GENOME.json ~/.fgfs/Aircraft/PA28/Sounds/engen
    python3 fg/make_fg_pack.py xml ~/.fgfs/Aircraft/PA28/PA28R-201-sound.xml \
        ~/.fgfs/Aircraft/PA28/PA28R-201-engen-sound.xml Aircraft/PA28/Sounds/engen \
        ~/.fgfs/Aircraft/PA28/Sounds/engen --engine 0
    fgfs-mga arrow --engen     # or -- --prop:/sim/sound/path=Aircraft/PA28/PA28R-201-engen-sound.xml

16 loops from 500 to 2750 rpm, 1 s each, a whole number of crank cycles so they wrap without a click.
Each loop's volume is a triangle written as a `<table>`: at most two loops play, and they sum to 1. The
pitch is rpm divided by the loop's own rpm. Everything else in the base file (start, wind, gear horn) is kept.
Make the xml from the plane's current sound file, so it keeps what the fleet installer added since.

Fades are written as tables on purpose. SimGear 2024.1.7 reads `<factor>`/`<offset>`/`<min>`/`<max>`
differently from how they look: it clamps factor times the property first, adds the offset outside the
clamp, and a negative factor makes the sound rise instead of fade (`xmlsound.cxx`, "Hack!"). The first
version used two such entries per loop and played all 16 loops at full volume at once.
`aircraft/real-sounds/tests/sg_xmlsound.py` copies SimGear's rules so the tests check what the sim does.

Not heard on the board yet. The fixed real-sound Arrow plays on the default build (Dec 26); the board's
AeonWave build was silent on Dec 25 for every Arrow sound file, so listen on the default build.
Driving the sound live from SimGine's cylinder pulses comes after SimGine level 1.
