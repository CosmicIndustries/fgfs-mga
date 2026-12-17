# mga-fdlas: FDLAS recorder and landing monitor

The FlightGear side of FDLAS (Flight Dynamics and Loads Analysis System). The analysis itself
lives in [CosmicIndustries/Open-FOQA](https://github.com/CosmicIndustries/Open-FOQA) (the `fdlas`
Python package); this add-on records flights in its telemetry format and shows a live summary
in the cockpit.

`install.sh` puts it in `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-fdlas/`, and `fgfs-mga` loads
it by default (it's in the `ADDONS` list). If your `~/.config/fgfs-mga/config` sets its own
`ADDONS`, add `mga-fdlas` there.

## In flight

- **Ctrl-L** (or the **FDLAS** menu) shows the landing monitor: live normal, longitudinal and
  lateral specific force in g, roll / pitch / yaw rates, the phase (taxi, takeoff roll,
  airborne, landing rollout), peak normal g since you reset it, and your last takeoff and
  landing: roll distance, rotation and lift-off speed; touchdown speed, sink rate, peak g, side
  g, bounces, nose wheel first or not.
- Each landing is compared only with your other landings this session ("firmer than 2 of your 3
  other landings"). There is no hard-landing limit: none has been validated for any aircraft.
- The FDLAS menu also resets the peak, starts a new recording file, and pauses recording.

## Recordings

Every flight is written to `~/.fgfs/Export/fdlas/<date-time>-<aircraft>.jsonl` (one FDLAS v0.1
record per sample, a few hundred KB a minute at 50 Hz) with a `.meta.json` sidecar. Analyse one
afterwards with the Open-FOQA package:

    python -m fdlas analyze ~/.fgfs/Export/fdlas/<file>.jsonl --history ~/.fgfs/Export/fdlas/

The add-on only reads properties; it never changes the aircraft.

## Settings

Properties under `/sim/fdlas` (defaults in `addon-config.xml`):

| Property | Default | |
|---|---|---|
| `recording` | true | write the `.jsonl` |
| `rate-hz` | 50 | most samples a second; the frame rate sets the real rate |
| `profile` | (empty) | force an aircraft profile (`pa28`, `generic`); empty matches `/sim/aircraft` |

## Aircraft profiles

`config/aircraft/<name>.xml` maps `/gear/gear[n]` to nose or main wheels and holds the event
detection settings (when an airborne stretch counts as a flight, the bounce window, roll start
and rollout end speeds). `pa28.xml` covers the PA-28 family; `generic.xml` is used for anything
else and treats the first three gear units as main wheels. A profile's `<reference>` block is
for POH values, each with its source; it's empty until someone checks them against the book.

## Tests

- `../tests/test_fdlas_contract.py`: source checks (no writes to the aircraft, the record has
  only schema fields, the profiles, Ctrl-L doesn't clash with the checklist's Ctrl-K).
- `../tests/fdlas-headless-test.sh [Open-FOQA checkout]`: flies one circuit in a headless
  FlightGear with the test-only `fdlas-driver` add-on, then checks the recording against the
  schema and the analysis against the live monitor. It runs on a virtual display, never on the
  board's screen.
