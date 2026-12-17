#!/usr/bin/env python3
"""make_winds_reference.py DIR: inputs and expected values for test_winds.nas (independent Python maths)."""
import calendar, importlib.util, math, os, pathlib, sys
from unittest.mock import patch

here = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("wa", here.parent / "winds-aloft.py")
wa = importlib.util.module_from_spec(spec); spec.loader.exec_module(wa)
d = pathlib.Path(sys.argv[1]); d.mkdir(parents=True, exist_ok=True)
NOW = calendar.timegm((2026, 12, 17, 15, 0, 0))
cache = d / "cache"; cache.mkdir(exist_ok=True)
(cache / "windtemp-all-06.txt").write_text((here / "fixtures/windtemp-sample.txt").read_text())
os.utime(cache / "windtemp-all-06.txt", (NOW, NOW))
with patch("urllib.request.urlopen", side_effect=OSError("offline")), patch.object(wa.time, "time", return_value=NOW):
    wa.main(["x", str(cache), str(d / "winds.txt"), "all"])

ref = []
for t in [(1970, 1, 1, 0, 0, 0), (2000, 2, 29, 23, 59, 59), (2026, 12, 17, 18, 0, 0), (2027, 1, 1, 0, 0, 0), (2100, 3, 1, 12, 0, 0)]:
    ref.append("E|%s|%d" % ("|".join(map(str, t)), calendar.timegm(t)))
def gc(a, b, c, e):
    r = math.radians
    h = math.sin(r(c - a) / 2) ** 2 + math.cos(r(a)) * math.cos(r(c)) * math.sin(r(e - b) / 2) ** 2
    return 2 * 6371000 * math.asin(math.sqrt(h)) / 1852
for p in [(33.63, -84.44, 32.13, -81.20), (21.32, -157.92, 21.98, -159.34), (10, 170, -10, -170)]:
    ref.append("G|%s|%.6f" % ("|".join(map(str, p)), gc(*p)))
# inverse-distance-squared blend of wind vectors (from-direction components)
def blend(st, ft):
    u = v = w = 0
    for (lv, dist) in st[:3]:
        if ft not in lv: continue
        dr, kt = lv[ft]; wt = 1 / dist ** 2
        u += wt * kt * math.sin(math.radians(dr)); v += wt * kt * math.cos(math.radians(dr)); w += wt
    u /= w; v /= w; kt = math.hypot(u, v)
    return (math.degrees(math.atan2(u, v)) + 360) % 360, kt
(_, _, _, st), = wa.parse((here / "fixtures/windtemp-sample.txt").read_text(), NOW)
lvl = lambda s: {ft: (x[0], x[1]) for ft, x in st[s].items()}
near = [(lvl("MCN"), 40.0), (lvl("ATL"), 70.0), (lvl("SAV"), 120.0)]
for ft in (3000, 6000, 18000, 34000, 39000):
    dr, kt = blend(near, ft)
    ref.append("W|%d|%.6f|%.6f" % (ft, dr, kt))
(d / "reference.txt").write_text("\n".join(ref) + "\n")
