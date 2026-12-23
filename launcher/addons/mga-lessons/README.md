# mga-lessons: scored training lessons with a live coach

Lessons for the fgfs-mga sim, starting with what MGA students fly first: a traffic pattern in the
PA-28-161 Warrior at KEZM, a straight-and-level drill for slow altitude and heading drift, a
short cross-country from KEZM to Macon, a straight-in autorotation in the Robinson R22, and the
ILS RWY 5 at Macon for instrument students. Each lesson is graded against the FAA Airman
Certification Standards (private pilot FAA-S-ACS-6C, helicopter ACS-15, instrument ACS-8C) and,
for the Warrior, MGA's own checklist, coaches you while you fly, and writes a scored result for the debrief and for career
mode.

`install.sh` puts it in `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-lessons/` and `fgfs-mga` loads it
by default (it's in the `ADDONS` list). If your `~/.config/fgfs-mga/config` sets its own `ADDONS`,
add `mga-lessons` there.

## Flying a lesson

- **Lessons** menu, or **Ctrl-D** for the coach window. The menu starts the Warrior pattern, the
  straight-and-level drill, the R22 autorotation or the Macon ILS directly; *Next lesson* and *Start selected* reach every lesson,
  including your own.
- At launch: `fgfs-mga --lesson warrior-pattern` (or `pattern` for the traffic pattern of whichever fleet
  aircraft you fly, or `straight-and-level`, or
  `warrior-xc-kezm-kmcn`, or `warrior-ils-kmcn`, or `fgfs-mga r22 --lesson r22-autorotation`).
- **Warrior pattern**: start anywhere on the field. The lesson begins when you roll down a runway
  and uses that runway: take off, climb at Vy, turn crosswind, fly downwind at 1,000 ft above the
  field, base, final at 70 KIAS, full-stop landing. A go-around ends the lesson without a landing
  grade; a touch-and-go grades the landing up to the touchdown.
- **Traffic pattern for this aircraft** (Lessons menu, or `--lesson pattern`): the same pattern lesson
  for each airplane in the MGA fleet table (Archer, Arrow, Seminole, Seneca, Citabria, Super Decathlon, Zlin,
  182S, 182RG, Super Cub, Skymaster, Dromader, Ag Cat, AT-502B, AT-802, An-2), picked by the aircraft you're
  in. Each uses that type's published Vy and final speed, its gear layout (tailwheel types are graded on a
  wheel landing or three-point touchdown, not "main wheels first"), and its landing gear's design sink rate.
  Where no checklist page gives a speed, the lesson grades you against your own steady speed and says so.
  The two ag airplanes use a 1,500 ft pattern (AIM 4-3-3, large and turbine aircraft).
- **Straight-and-level**: start it in cruise. It takes your altitude (nearest 100 ft), heading
  (nearest 5 deg) and speed (nearest 5 kt) as targets for 10 minutes.
- **Cross-country, KEZM to KMCN**: take off from Eastman and fly to Macon over Cochran Airport
  (48A) at 4,500 ft. The clock starts 2 nm out on the course line; each checkpoint's ETA comes from
  the lesson's planned groundspeed (105 kt). A checkpoint counts at your closest point to it
  within 1 nm, or when you pass abeam it. The coach tells you when you're more than 1 nm off the
  line and which way to turn, and watches your cruise altitude. It ends when you land at Macon; a
  landing anywhere else on the last leg ends it as incomplete.
- **R22 autorotation**: fly toward a runway, lined up with it, at 500 ft AGL or more with the
  engine running. Take the power off: key or magnetos off, or the clutch switch off. The lesson
  starts at that moment and picks the runway ahead (the nearer centerline when two are parallel);
  the landing point is 500 ft past its threshold. Glide at 65 KIAS with the rotor at 97 to 110%,
  flare at about 40 ft, level the skids at about 8 ft. It ends at touchdown, or at a stabilized
  hover if you bring the power back (power recovery). The coach watches rotor speed first, then
  airspeed, and calls the flare and the level-off.
- **ILS RWY 5 at Macon (KMCN)**: start it on the way in, before the glideslope (for example near
  BLSKY at 2,000 ft). Tune NAV1 to 109.5, identify I-MCN and set the course to 054 yourself; the
  lesson only reads the radio and tells you until it hears the localizer, and the radio needs
  avionics power like the real one. It begins when the localizer is alive and you're heading
  inbound, grades the localizer before the glideslope, your altitude where you meet the glideslope
  (2,000 ft), then both needles and your speed down to the DA (545 ft). Below the DA it records
  whether you landed or went missed and ends on the runway or 300 ft into the climb. The coach
  says which way the needles want you: localizer first, then glideslope, then speed.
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
| Landing rate (sink rate at touchdown) | at most 514 ft/min | 14 CFR 23.473(d): the landing gear's limit descent velocity, 4.4 (W/S)^0.25 ft/s with the Warrior's 2,440 lb and 170 sq ft |
| Side drift, centerline offset, bounces, peak g | shown, not graded | The ACS asks for no side drift and the centerline but gives no number |

The landing rate is the gear's certification design value, the sink the gear is built to take at maximum
weight. It is a ceiling, not a good landing; a normal landing is far softer. The result also gives the sink
rate as a share of it.

KEZM is runways 2/20, both left traffic, field elevation 303 ft (FAA data via AirNav, effective
26 Nov 2026), so pattern altitude is 1,300 ft MSL. The lesson works at any runway you take off
from and notes it in the result when that isn't KEZM.

Straight-and-level (`lessons/straight-and-level.xml`): altitude +/-200 ft, heading +/-20 deg,
airspeed +/-10 kt (ACS PA.VIII.A.S2). It also shows your time within 50 ft and 5 deg, and your
average climb rate and turn rate, which is what a slow drift looks like in numbers.

Cross-country (`lessons/warrior-xc-kezm-kmcn.xml`), FAA-S-ACS-6C Area VI Task A:

| Item | Tolerance | Source |
|---|---|---|
| Position | within 3 nm of the route, 90% of the time | PA.VI.A.S5 |
| Checkpoints (Cochran, Macon) | within 5 minutes of the ETA (the worst one counts) | PA.VI.A.S6 |
| Cruise altitude (from first reaching it to 12 nm from Macon) | 4,500 ft +/-200 | PA.VI.A.S7; 4,500 because the course is northwest (14 CFR 91.159) |
| Track against the course (not in the minute after a checkpoint turn) | +/-15 deg | PA.VI.A.S7 asks for heading +/-15; the lesson can't know your wind correction, so it checks the track |

The route is 13.3 nm to Cochran and 25.9 nm on to Macon (39.2 nm, from FlightGear's airport
data). 105 kt is the lesson's planning number, not a standard: copy the file to your own lesson
folder and put your flight log's groundspeed and altitude in it. The checkpoint times and how far
from each one you passed are in the result under `metrics.checkpoints`.

ILS RWY 5 at KMCN (`lessons/warrior-ils-kmcn.xml`), FAA-S-ACS-8C Area VI Task B, numbers from the
FAA chart (ILS or LOC RWY 5, Amdt 4A, 29 Oct 2026: I-MCN 109.5, course 054, glideslope 3.00 deg,
intercept 2,000 ft at ALLMN, TDZE 345, DA 545):

| Item | Tolerance | Source |
|---|---|---|
| Localizer before the glideslope (from first inside 3/4 scale) | worst deflection 3/4 scale or less | IR.VI.B.S9 |
| Altitude where you meet the glideslope | 2,000 ft +/-100 | IR.VI.B.S9 |
| Airspeed before the glideslope | your own middle speed +/-10 kt | IR.VI.B.S9 |
| Localizer and glideslope, glideslope intercept to the DA | worst deflection 3/4 scale or less, each | IR.VI.B.S12 |
| Airspeed on the glideslope | your own middle speed +/-10 kt | IR.VI.B.S12 ("desired airspeed") |
| Mean descent rate (with the rate the glideslope needs at your groundspeed), needles at the DA, landed or missed, lowest point below the DA, touchdown | shown, not graded | IR.VI.B.S11, S13, S14 |

Full scale is FlightGear's nav radio's: 10 needle units for the localizer (its width comes from
the runway) and 0.7 deg either side of the glideslope. Check the current chart before you use
these numbers outside the sim.

R22 autorotation (`lessons/r22-autorotation.xml`):

| Item | Tolerance | Source |
|---|---|---|
| Glide airspeed (from 3 s after the power cut down to 40 ft) | 65 KIAS +/-10 | R22 POH Sec. 3 (11 May 2020): glide at about 65 KIAS; FAA-S-ACS-15 PH.VI.B.S7 (+/-10 kt) |
| Rotor speed in the glide | 97 to 110% | R22 POH Sec. 3; ACS-15 PH.VI.B.S8 (rotor within normal limits) |
| Lowest and highest rotor speed, entry to the end | 90% to 110% | R22 POH Sec. 2 rotor speed limits, power off (459 to 561 RPM, so 100% = 510 RPM) |
| Distance from the landing point at touchdown or hover | 200 ft | ACS-15 PH.VI.B.S12 |
| Sink rate at touchdown (when you touch down) | at most 501 ft/min | 14 CFR 27.725(a): 13-inch drop, 8.35 ft/s |
| Entry height, airspeed at the flare, ground speed at 8 ft, pitch, nose off the track, rotor at the end | shown, not graded | POH flare and touchdown steps |

In FlightGear's R22 the rotor speed is `/rotors/main/rpm` (530 RPM, 104%, when governed) and the
engine drives the rotor only while `/engines/engine/clutch-engaged` is true, which is how the
lesson sees the power cut. Starting the R22 in the air leaves its rotor stopped; the lesson
waits for flight rotor speed (80% or more) before it counts an entry, so start on the ground.

A sampled item passes when you're inside the tolerance at least 90% of the time
(`pass-fraction`, our setting, so a brief excursion you correct right away doesn't fail you). Its
score is the share of time in tolerance; a one-time item scores 100 or 0. The lesson score is the
weighted average; **Meets the standard** needs every graded item to pass. A lesson that ends in a
go-around, a stop or a time-out is graded **incomplete**.

This is a simulator and these are its readings. It doesn't replace your instructor's judgment.

## Making your own lesson

Copy a file from `lessons/` to `~/.fgfs/Export/mga-lessons/lessons/`, change `<id>` (or keep it to
replace the built-in one) and the numbers, then *Lessons > Reload lesson files*. A lesson has a
`<type>` (`pattern`, `hold`, `autorotation`, `crosscountry` or `approach`), the settings for that type, and `<criteria>`:

- `band`: a value sampled through a phase. `phase` is `climb`, `downwind`, `final` (pattern),
  `hold`, `glide` (autorotation), `enroute` and `cruise` (cross-country), or `intermediate` and
  `final` (approach); `metric` is `ias-kt`,
  `alt-above-field-ft` (pattern), `alt-dev-ft`, `hdg-dev-deg`, `ias-dev-kt` (hold), `ias-kt`,
  `rotor-rpm-pct` (autorotation), `xtk-nm` (enroute), `alt-dev-ft` or `trk-dev-deg` (cruise). `target`, or `target-from` `tpa` (pattern altitude) or `median` (your own
  steady value); `low` and `high` around it; `pass-fraction`; `weight`.
- `event`: one measured value with `min` and/or `max`: `crosswind-turn-below-tpa-ft`,
  `crosswind-turn-past-end-ft`, `touchdown-past-aim-ft`, `nose-wheel-first`, `touchdown-drift-deg`;
  autorotation: `rotor-rpm-lowest-pct`, `rotor-rpm-highest-pct`, `termination-from-point-ft`;
  cross-country: `checkpoint-eta-worst-min`; approach: `intermediate-loc-max`, `final-loc-max`,
  `final-gs-max` (fractions of full scale) and `gs-intercept-alt-dev-ft`.
- `report`: shown and saved, not graded: `touchdown-centerline-ft`, `touchdown-sink-fpm`,
  `bounces`, `touchdown-peak-g`, `mean-vs-fpm`, `mean-turn-dpm`; autorotation: `entry-agl-ft`,
  `flare-ias-kt`, `level-groundspeed-kt`, `termination-pitch-deg`, `termination-drift-deg`,
  `termination-rotor-rpm-pct`, `touchdown-sink-fpm`; cross-country: `level-at-nm`; approach:
  `final-mean-vs-fpm`, `glideslope-vs-fpm`, `da-loc-norm`, `da-gs-norm`, `went-missed`,
  `lowest-below-da-ft`, `touchdown-past-threshold-ft`, `touchdown-centerline-ft`.
- A cross-country lesson's `<crosscountry>` block has the cruise altitude, the planned
  groundspeed, where the clock starts (`departure-nm`), where cruise ends (`descent-nm`), how close
  counts as passing a checkpoint (`passage-nm`), whether to end with a landing (`land`), and the
  `waypoint`s, each an `airport` or a `lat`/`lon`, with a `name`. A lesson can set its own
  `max-minutes`.
- An approach lesson's `<approach>` block has the `nav-index` to read (0 is NAV1), the
  `frequency-mhz`, `ident`, magnetic `course-deg`, `runway`, `glideslope-deg`, `tdze-ft`, `da-ft`,
  the glideslope intercept altitude (`faf-altitude-ft`) and how far to climb on a missed approach
  before the lesson ends (`missed-climb-ft`). Take them from the current chart.
- An autorotation lesson's `<autorotation>` block names the rotor speed property and its 100%
  RPM, one or more `power-off-when` property/value pairs, the landing point past the threshold
  and the flare and level-off heights. For another helicopter, take these from its flight manual
  and its FlightGear model.
- `graded` false keeps an item visible without counting it. `when-measured` true grades an event only when
  it happened (a power recovery has no touchdown sink). Put the number's origin in `source`.
- Landing rate: an `event` on `touchdown-sink-fpm` with a `max` (criterion id `landing-rate`) and a
  `report` on `touchdown-sink-pct-of-limit` (% of the gear's limit). A `<spec>` block gives `<aircraft>` and `<limit-sink-fpm>`,
  and a `<gear>` block gives `<type>` (`tricycle` or `tailwheel`), `<nose>` or `<tail>` and `<main>` indexes
  into `/gear/gear[n]` (these override the settings below). A pattern block may set `final-window-high-ft` and
  `final-window-low-ft`.
- The fleet lessons in `lessons/fleet/` are written by `launcher/fleet-specs/make_fleet_files.py` from
  `launcher/fleet-specs/fleet-specs.json` (each speed, weight and wing area with its source). Change the JSON
  and run the script; `--check` fails when the files are out of date.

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

`../tests/lessons-headless-test.sh [unit|good|sloppy|hold|auto|all]`: Nasal syntax and the scoring unit
tests with SimGear's own interpreter (`nasal-run.c`), then three flights in a headless FlightGear
with the test-only `lessons-driver` add-on: a pattern flown to the numbers (expects *meets the
standard*), one flown high, fast and long (expects exactly those three misses), and a shortened
straight-and-level drill with a slow climb built in (expects the drift in the result and the coach
to have spoken). `auto` plays two scripted autorotations with the null flight model (the
test-only `lessons-auto-driver` add-on and a test copy of the R22 lesson): one to the POH numbers
(expects *meets the standard*, touchdown 2 ft from the point) and one fast with the rotor low,
landing long (expects exactly glide airspeed, glide rotor speed and landing point missed). The
real R22 is checked on the board, because its in-air start has the rotor stopped. `xc` plays two
scripted cross-countries the same way (a test copy routed Honolulu, a fix 4 nm west, Kalaeloa):
one on the line and on time (expects *meets the standard*), one slow, 350 ft high and 4 nm off the
second leg (expects exactly route, checkpoint ETA and cruise altitude missed). The flights run on a virtual display with scenery drawing off, never on the board's
screen.

On the cloud test bench (`tests/bench/`, FlightGear 2024.1.7 with the board's PA28), fly the real
Warrior through the launcher with the bench's pattern pilot:

    BENCH=~/fgbench RUNWAY=04L bash tests/bench/fly-pattern.sh lesson1 -- \
      --addons "$PWD/tests/bench/addons/bench-pattern $PWD/launcher/addons/mga-lessons" --lesson warrior-pattern
