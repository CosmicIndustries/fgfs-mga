#!/usr/bin/env python3
"""Cross-check: mga-wxradar's Nasal solver against aircraft/weather/radar.py, gate by gate.

    python3 wxradar_xcheck.py cases OUT.xml        write the test cases for the Nasal side
    python3 wxradar_xcheck.py compare FG_LOG       compare FlightGear's XCHK lines with radar.py

The Nasal side is the test-only add-on wxradar-xcheck (run FlightGear with
--addon=.../mga-wxradar --addon=.../wxradar-xcheck --prop:/test/xcheck-file=OUT.xml); it prints one
"XCHK case az gate dbz atten id" line per return and "XCHK-END n" when done.
"""
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "aircraft/weather"))
from radar import RadarConfig, StormCell, scan_azimuth  # noqa: E402

CELLS = [
    StormCell(east_m=0.0, north_m=20000.0, radius_m=4000.0, base_altitude_m=0.0, top_altitude_m=9000.0,
              reflectivity_dbz=50.0, attenuation_db_per_km=3.0, cell_id="ahead"),
    StormCell(east_m=1500.0, north_m=40000.0, radius_m=5000.0, base_altitude_m=0.0, top_altitude_m=8000.0,
              reflectivity_dbz=42.0, attenuation_db_per_km=1.0, cell_id="behind"),
    StormCell(east_m=-25000.0, north_m=30000.0, radius_m=3000.0, base_altitude_m=2000.0, top_altitude_m=6000.0,
              reflectivity_dbz=28.0, attenuation_db_per_km=0.5, cell_id="left-high"),
]
CASES = []
for heading in (0.0, 350.0):
    for tilt in (0.0, 4.0, -3.0):
        for az in (-40.0, -10.0, 0.0, 2.0, 30.0):
            CASES.append(dict(own_alt_m=1500.0, heading_deg=heading, az_offset_deg=az, tilt_deg=tilt,
                              max_range_m=74080.0, gate_m=74080.0 / 120, hbw_deg=3.0, vbw_deg=3.0))


def python_returns():
    out = {}
    for i, c in enumerate(CASES):
        cfg = RadarConfig(own_altitude_m=c["own_alt_m"], heading_deg_true=c["heading_deg"],
                          azimuth_offset_deg=c["az_offset_deg"], tilt_deg=c["tilt_deg"],
                          max_range_m=c["max_range_m"], gate_size_m=c["gate_m"],
                          horizontal_beamwidth_deg=c["hbw_deg"], vertical_beamwidth_deg=c["vbw_deg"])
        for gate in scan_azimuth(CELLS, cfg):
            if gate.echo is not None:
                out[(i, gate.gate_index)] = (gate.echo.received_reflectivity_dbz, gate.echo.two_way_attenuation_db,
                                             gate.echo.source_cell_id)
    return out


def write_cases(path):
    lines = ['<?xml version="1.0"?>', "<PropertyList>"]
    for k, cell in enumerate(CELLS):
        lines.append(f'  <cell n="{k}"><east>{cell.east_m}</east><north>{cell.north_m}</north>'
                     f'<radius>{cell.radius_m}</radius><base>{cell.base_altitude_m}</base><top>{cell.top_altitude_m}</top>'
                     f'<dbz>{cell.reflectivity_dbz}</dbz><atten>{cell.attenuation_db_per_km}</atten>'
                     f'<hydro>{cell.hydrometeor}</hydro><id>{cell.cell_id}</id></cell>')
    for i, c in enumerate(CASES):
        lines.append(f'  <case n="{i}">' + "".join(f"<{k}>{v}</{k}>" for k, v in c.items()) + "</case>")
    lines.append("</PropertyList>")
    Path(path).write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{path}: {len(CASES)} cases, {len(CELLS)} cells")


def compare(log):
    text = Path(log).read_text(encoding="utf-8", errors="replace")
    if not re.search(r"XCHK-END (\d+)", text):
        raise SystemExit("FAIL: no XCHK-END line in the FlightGear log")
    nasal = {}
    for m in re.finditer(r"XCHK (\d+) (\d+) ([-\d.]+) ([-\d.]+) (\S+)", text):
        nasal[(int(m.group(1)), int(m.group(2)))] = (float(m.group(3)), float(m.group(4)), m.group(5))
    py = python_returns()
    bad = 0
    for key in sorted(set(py) | set(nasal)):
        a, b = py.get(key), nasal.get(key)
        if a is None or b is None or abs(a[0] - b[0]) > 1e-6 or abs(a[1] - b[1]) > 1e-6 or a[2] != b[2]:
            bad += 1
            if bad <= 10:
                print("MISMATCH case/gate", key, "python", a, "nasal", b)
    print(f"{len(py)} returns from radar.py, {len(nasal)} from Nasal, {bad} mismatches")
    if bad or not py:
        raise SystemExit("FAIL")
    print("PASS: Nasal solver matches radar.py gate by gate")


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "cases":
        write_cases(sys.argv[2])
    elif len(sys.argv) == 3 and sys.argv[1] == "compare":
        compare(sys.argv[2])
    else:
        raise SystemExit(__doc__)
