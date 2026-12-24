# mga-wxradar: weather radar (Ctrl-Y)

A weather-radar screen for practice: a 120-degree picture with range (10, 20, 40, 80 NM), tilt (-15 to +15 deg),
gain and WX / STBY / OFF. The antenna sweeps one 2-degree line at a time; each line is worked out with the same
beam, tilt and two-way attenuation maths as `aircraft/weather/radar.py` (a Nasal port, checked gate by gate
against the Python with `tests/wxradar_xcheck.py`). A strong cell shades what is behind it, as a real radar does.

**What it shows (from 1.1.0).** By default the screen shows FlightGear's own weather, read every sweep:
- **Advanced Weather** running: each rain or snow effect volume it has placed (circle, ellipse or rectangle,
  bottom and top altitude, rain or snow strength) becomes a precipitation region. Cumulonimbus volumes give the
  strongest returns.
- **Basic weather** (METAR): `rain-norm` / `snow-norm` everywhere around you, from the ground to the top of the
  lowest broken or overcast layer. METAR -RA, RA and +RA give light, moderate and heavy rain.
- Clouds with no precipitation give no echo, as on a real X-band radar. The screen says LIVE and names the source.

Rain strength becomes rain rate with the NWS intensity classes (light up to 2.5 mm/h, moderate up to 7.6 mm/h,
heavy to 50 mm/h), then reflectivity with Marshall-Palmer (Z = 200 R^1.6; snow Z = 2000 R^2, our estimate),
and two-way attenuation with ITU-R P.838-3 at 10 GHz. Beam height uses the 4/3-earth radius; a region that
fills only part of the beam is scaled down for that.

**Instructor cells.** Radar menu > Show the instructor's cells, a practice cell or a scenario file switch the
screen to SIMULATED (amber): then only those cells show, and FlightGear's weather is ignored. Radar menu >
Show FlightGear's weather (live) switches back.

Not modelled: ground clutter, refraction beyond 4/3 earth, antenna stabilisation, side lobes, Doppler or
turbulence, hail. FlightGear's basic-weather 3D cloud positions are random and not exposed, so in basic weather
the rain is spread evenly rather than under each cloud. Most MGA trainers (Archer, Seminole) have no onboard
radar; this is a training screen, not a claim that they do.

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
`visible`, `source` (live or synthetic), `live-source`, `live-regions`, and `scenario/cell[n]/...`. Nothing outside this branch is written.

## Tested (2026-12-17, cloud, FlightGear 2020.3.18 under Xvfb)
Nasal solver vs radar.py: 30 cases, 217 returns, 0 differences. Screen drawn with the PHNL scenario in a C172P
and in the Seminole NXi with the flight bag open too. Not yet run on the ROCK 5B+ (2024.1.7).
