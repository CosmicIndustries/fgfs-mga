# mga-tower-hours

Part-time control towers keep their real hours. Red Griffin ATC answers as the tower at any hour;
with this add-on, outside a tower's published hours a Red Griffin call on that tower's or ground's
frequency gets the CTAF note instead of a clearance, and Red Griffin's own calls (squawk checks,
altitude changes) stay quiet there. When the tower opens or closes during a flight within 30 nm,
you get one line saying so. Red Griffin's files are not changed (its `pilotRequest` and
`atcMessage` are wrapped at run time).

| Field | Tower | Hours (local) | Source |
|---|---|---|---|
| KEZM Heart of Georgia | Tower 124.55, Ground 121.175 | Mon-Thu 0700-1800, Fri 0800-1200; closed Sat and Sun | AirNav, FAA data effective 24 Dec 2026 |

- Local time comes from the sim clock (`/sim/time/utc/*`), so `--timeofday` and `--start-date-*` count;
  US daylight saving time is worked out (second Sunday of March to first Sunday of November).
- Federal holidays are not in the published data, so they are not modelled.
- Off for one flight: `fgfs-mga ... -- --prop:/sim/mga-tower-hours/enabled=false`.
- `/sim/mga-tower-hours/KEZM/open` shows the state.
- Tests: `launcher/addons/tests/tower-hours-test.sh` (clock and hours against Python's time-zone data,
  1,244 checks); bench: `tests/bench/check-rgatc.sh` with `EXTRA_ADDONS` and `TOD` (see its header).
