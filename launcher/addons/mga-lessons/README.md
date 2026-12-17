# mga-lessons: scored training lessons with a live coach

Lessons for the fgfs-mga sim, starting with what MGA students fly first: a traffic pattern in the
PA-28-161 Warrior at KEZM, and a straight-and-level drill for slow altitude and heading drift.
Each lesson is graded against the FAA Private Pilot ACS (FAA-S-ACS-6C) and MGA's own Warrior
checklist, coaches you while you fly, and writes a scored result for the debrief and for career
mode.

`install.sh` puts it in `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-lessons/` and `fgfs-mga` loads it
by default (it's in the `ADDONS` list). If your `~/.config/fgfs-mga/config` sets its own `ADDONS`,
add `mga-lessons` there.

## Flying a lesson

- **Lessons** menu, or **Ctrl-D** for the coach window. The menu starts the Warrior pattern or the
  straight-and-level drill directly; *Next lesson* and *Start selected* reach every lesson,
  including your own.
- At launch: `fgfs-mga --lesson warrior-pattern` (or `straight-and-level`).
- **Warrior pattern**: start anywhere on the field. The lesson begins when you roll down a runway
  and uses that runway: take off, climb at Vy, turn crosswind, fly downwind at 1,000 ft above the
  field, base, final at 70 KIAS, full-stop landing. A go-around ends the lesson without a landing
  grade; a touch-and-go grades the landing up to the touchdown.
- **Straight-and-level**: start it in cruise. It takes your altitude (nearest 100 ft), heading
  (nearest 5 deg) and speed (nearest 5 kt) as targets for 10 minutes.
- On final the coach also watches your path: it tells you when you're more than 0.3 deg high or
  low of a 3-degree path to the aim point (the PAPI's angle at KEZM), in feet at that distance,
  once the airspeed is where it should be.
- The coach window shows the targets, how much of each graded item has been in tolerance so far,
  and one cue at a time. A cue also pops up once it has lasted 3 seconds (at most every 10 s) so a
  brief wobble you've already caught doesn't nag you. Cues come in the order an instructor fixes
  things: bank first (a low wing is what makes the heading creep), then pitch and trim, then
  heading, then speed.
- *Stop lesson* grades whatever was flown so far.

## What is graded, and where each number comes from

Warrior pattern (`lessons/warrior-pattern-kezm.xml`):

| Item | Tolerance | Source |
|---|---|---|
| Climb at Vy (200 ft above the field to 300 ft below pattern altitude) | 79 KIAS +10/-5 | MGA Warrior checklist (Vy 79); ACS PA.IV.A.S13 |
| Crosswind turn | within 300 ft of pattern altitude, at least 1/2 mile past the departure end | AIM 4-3-3 |
| Downwind altitude (from 10 s after rolling out until abeam the aim point) | 1,000 ft above the field +/-100 | AIM 4-3-3 (1,000 ft AGL); ACS PA.III.B.S5 |
| Downwind airspeed | +/-10 kt of the speed you settle on | ACS PA.III.B.S5 (MGA's checklist gives no downwind speed) |
| Final airspeed (500 to 50 ft above the runway) | 70 KIAS +10/-5 | MGA Warrior checklist (70 on final); ACS normal approach |
| On a 3-degree path to the aim point (500 to 50 ft) | +/-0.5 deg, coached and shown, not graded | KEZM 2 and 20 have 3.00-deg PAPIs; the ACS asks for a stabilized approach but gives no path number |
| Touchdown point | on, or up to 400 ft past, the aim point (the 1,000-ft aiming point markings) | ACS normal approach and landing |
| Main wheels first | nose wheel touches last | ACS: proper pitch attitude at touchdown |
| Side drift, centerline offset, sink rate, bounces, peak g | shown, not graded | The ACS asks for no side drift and the centerline but gives no number; no hard-landing limit is used (same rule as FDLAS) |

KEZM is runways 2/20, both left traffic, field elevation 303 ft (FAA data via AirNav, effective
26 Nov 2026), so pattern altitude is 1,300 ft MSL. The lesson works at any runway you take off
from and notes it in the result when that isn't KEZM.

Straight-and-level (`lessons/straight-and-level.xml`): altitude +/-200 ft, heading +/-20 deg,
airspeed +/-10 kt (ACS PA.VIII.A.S2). It also shows your time within 50 ft and 5 deg, and your
average climb rate and turn rate, which is what a slow drift looks like in numbers.

A sampled item passes when you're inside the tolerance at least 90% of the time
(`pass-fraction`, our setting, so a brief excursion you correct right away doesn't fail you). Its
score is the share of time in tolerance; a one-time item scores 100 or 0. The lesson score is the
weighted average; **Meets the standard** needs every graded item to pass. A lesson that ends in a
go-around, a stop or a time-out is graded **incomplete**.

This is a simulator and these are its readings. It doesn't replace your instructor's judgment.

## Making your own lesson

Copy a file from `lessons/` to `~/.fgfs/Export/mga-lessons/lessons/`, change `<id>` (or keep it to
replace the built-in one) and the numbers, then *Lessons > Reload lesson files*. A lesson has a
`<type>` (`pattern` or `hold`), the settings for that type, and `<criteria>`:

- `band`: a value sampled through a phase. `phase` is `climb`, `downwind`, `final` (pattern) or
  `hold`; `metric` is `ias-kt`, `alt-above-field-ft` (pattern) or `alt-dev-ft`, `hdg-dev-deg`,
  `ias-dev-kt` (hold). `target`, or `target-from` `tpa` (pattern altitude) or `median` (your own
  steady value); `low` and `high` around it; `pass-fraction`; `weight`.
- `event`: one measured value with `min` and/or `max`: `crosswind-turn-below-tpa-ft`,
  `crosswind-turn-past-end-ft`, `touchdown-past-aim-ft`, `nose-wheel-first`, `touchdown-drift-deg`.
- `report`: shown and saved, not graded: `touchdown-centerline-ft`, `touchdown-sink-fpm`,
  `bounces`, `touchdown-peak-g`, `mean-vs-fpm`, `mean-turn-dpm`.
- `graded` false keeps an item visible without counting it. Put the number's origin in `source`.

## Results (for the debrief and career mode)

- `~/.fgfs/Export/mga-lessons/<yyyymmdd-hhmmss>-<lesson>.json`: the whole lesson, schema
  `mga-lesson-result/1`: lesson, pilot (callsign), aircraft, airport and runway, outcome, score
  (0-100), grade (`meets-standard`, `not-yet`, `incomplete`), every criterion with its value,
  tolerance, time in tolerance and source, the phase times, the raw metrics, and the cues the coach
  gave.
- `~/.fgfs/Export/mga-lessons/history.jsonl`: one line per lesson: lesson, time, pilot, aircraft,
  airport, outcome, score, grade, and which items passed and missed. Career mode reads this file.
- `tools/lesson_report.py RESULT.json` prints a debrief; `--history` lists every lesson and your
  best score per lesson (`--json` for programs); `--check` validates a file against the schema.

When the FDLAS add-on (mga-fdlas) is loaded, the landing's sink rate, bounces, peak g and
nose-first flag come from its landing monitor for the same touchdown (it samples faster); the
result says so under `fdlas`. Without it the lesson measures them itself.

## Settings

Properties under `/sim/mga-lessons` (defaults in `addon-config.xml`): `popups`, `cue-interval-s`,
`show-debrief`, `max-minutes`, `roll-start-kt`, and the nose and main gear indexes
(`nose-gear`, `main-gear-a`, `main-gear-b`; PA-28 and C172 use 0, 1, 2).

## Tests

`../tests/lessons-headless-test.sh [unit|good|sloppy|hold|all]`: Nasal syntax and the scoring unit
tests with SimGear's own interpreter (`nasal-run.c`), then three flights in a headless FlightGear
with the test-only `lessons-driver` add-on: a pattern flown to the numbers (expects *meets the
standard*), one flown high, fast and long (expects exactly those three misses), and a shortened
straight-and-level drill with a slow climb built in (expects the drift in the result and the coach
to have spoken). The flights run on a virtual display with scenery drawing off, never on the board's
screen.

On the cloud test bench (`tests/bench/`, FlightGear 2024.1.7 with the board's PA28), fly the real
Warrior through the launcher with the bench's pattern pilot:

    BENCH=~/fgbench RUNWAY=04L bash tests/bench/fly-pattern.sh lesson1 -- \
      --addons "$PWD/tests/bench/addons/bench-pattern $PWD/launcher/addons/mga-lessons" --lesson warrior-pattern
