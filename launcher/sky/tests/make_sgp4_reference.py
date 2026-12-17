#!/usr/bin/env python3
"""make_sgp4_reference.py OUT_DIR: reference positions from the `sgp4` package (Vallado's code) for
test_sgp4_nasal.sh. Needs `pip install sgp4` (test machine only; FlightGear and the launcher don't use it).
Writes OUT_DIR/elements.txt (satellites.py format, from the SGP4 verification set, near-Earth only) and
OUT_DIR/reference.txt: norad|tsince_min|x|y|z (TEME km), plus OUT_DIR/gmst.txt: jd|gmst_rad."""
import importlib.util, math, pathlib, sys
from sgp4.api import Satrec, WGS72
from sgp4.propagation import gstime
import sgp4

out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
spec = importlib.util.spec_from_file_location("satellites", pathlib.Path(__file__).resolve().parents[1] / "satellites.py")
sat = importlib.util.module_from_spec(spec); spec.loader.exec_module(sat)

ver = (pathlib.Path(sgp4.__file__).parent / "SGP4-VER.TLE").read_text().splitlines()
text, ranges = [], {}
for i, l in enumerate(ver):
    if l.startswith("1 ") and i + 1 < len(ver) and ver[i + 1].startswith("2 "):
        l2 = ver[i + 1]
        extra = l2[69:].split()
        norad = int(l[2:7])
        text += ["TEST %d" % norad, l[:69], l2[:69]]
        if len(extra) == 3:
            ranges[norad] = tuple(float(x) for x in extra)
# plus the ISS example TLE from Wikipedia's "Two-line element set" article (negative drag term)
text += ["TEST 25544", "1 25544U 98067A   08264.51782528 -.00002182  00000-0 -11606-4 0  2927",
         "2 25544  51.6416 247.4627 0006703 130.5360 325.0288 15.72125391563537"]
ranges[25544] = (-1440.0, 4320.0, 37.0)
rows, refs, checked = [], [], 0
for norad, rec in sat.parse("\n".join(text), "visual"):
    s = Satrec.twoline2rv(*[x for x in text[text.index("TEST %d" % norad) + 1:][:2]], WGS72)
    assert abs((s.jdsatepoch + s.jdsatepochF) - rec["epoch"]) < 1e-8, norad
    if 2 * math.pi / rec["n"] >= 225.0:
        continue
    rows.append("%d|%s|%.8f|%.8e|%.7f|%.10f|%.10f|%.10f|%.12e|%.10f|%.2f" % (
        norad, rec["name"], rec["epoch"], rec["bstar"], rec["ecc"], rec["argp"], rec["incl"], rec["ma"], rec["n"], rec["raan"], rec["mag"]))
    a, b, step = ranges.get(norad, (0.0, 1440.0, 120.0))
    t = a
    while t <= b + 1e-9:
        e, r, v = s.sgp4_tsince(t)
        if e == 0:
            refs.append("%d|%.6f|%.9f|%.9f|%.9f" % (norad, t, *r)); checked += 1
        t += step
(out / "elements.txt").write_text("\n".join(rows) + "\n")
(out / "reference.txt").write_text("\n".join(refs) + "\n")
(out / "gmst.txt").write_text("\n".join("%.8f|%.12f" % (jd, gstime(jd)) for jd in
                                        (2451545.0, 2460000.25, 2461391.5734, 2462000.9)) + "\n")
print(f"{len(rows)} near-Earth satellites, {checked} reference positions")
