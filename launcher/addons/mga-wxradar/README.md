# mga-wxradar: simulated weather radar (Ctrl-Y)

A weather-radar screen for practice: a 120-degree picture with range (10, 20, 40, 80 NM), tilt (-15 to +15 deg),
gain and WX / STBY / OFF. The antenna sweeps one 2-degree line at a time; each line is worked out with the same
beam, tilt and two-way attenuation maths as `aircraft/weather/radar.py` (a Nasal port, checked gate by gate
against the Python with `tests/wxradar_xcheck.py`). A strong cell shades what is behind it, as a real radar does.

**It is simulated.** The returns come only from storm cells an instructor sets up. FlightGear's own clouds and
`rain-norm` are never turned into radar returns, and the screen says SIMULATED. Not modelled: ground clutter,
refraction, antenna stabilisation, side lobes, Doppler/turbulence. Most MGA trainers (Archer, Seminole) have no
onboard radar; this is a training screen, not a claim that they do.

## Cells
- **Radar menu > Put a practice storm cell 15 NM ahead**: one 45 dBZ cell, 3 NM across, surface to 30,000 ft.
- **A scenario file**: write the JSON described in `aircraft/weather/README.md`, convert it with
  `python3 tools/scenario_to_xml.py my.json my.xml` (same checks as the Python reference), put the XML in this
  add-on's `scenarios/` folder or anywhere under `~/.fgfs`, and start with
  `--prop:/instrumentation/mga-wxradar/scenario-file=my.xml` (a bare name means `scenarios/`).
  FlightGear only lets add-ons read files under `~/.fgfs`, FG_ROOT, aircraft and add-on folders.
- Examples: `scenarios/kezm-line-west` (three cells 20-30 NM west of KEZM), `scenarios/phnl-test-east` (cloud tests).

## Properties
`/instrumentation/mga-wxradar/`: `mode`, `range-nm`, `tilt-deg`, `gain-db`, `status`, `bad-cells`, `sweeps`,
`visible`, and `scenario/cell[n]/...`. Nothing outside this branch is written.

## Tested (2026-12-17, cloud, FlightGear 2020.3.18 under Xvfb)
Nasal solver vs radar.py: 30 cases, 217 returns, 0 differences. Screen drawn with the PHNL scenario in a C172P
and in the Seminole NXi with the flight bag open too. Not yet run on the ROCK 5B+ (2024.1.7).
