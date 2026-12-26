#!/usr/bin/env python3
"""Write data/fishway.xml for the fish passage survey at Juliette Dam (mga-career, fgfs-mga, GPL-2.0-or-later).

    make_fishway.py [--osm OVERPASS.json]

The route of a nature-like fish bypass on the east (Jones County) bank of the Ocmulgee River at Juliette, Georgia,
from the pool below the dam to the reservoir above it, laid out for the mission (not an engineering design).
Sources:
  dam       National Inventory of Dams: Juliette Power Dam GA04979 (33.106111, -83.795556) and East Juliette
            Project Dam GA03019 (33.106111, -83.792778), both 20 ft high, built 1921; the dam line from
            OpenStreetMap way 447997647 ("Juliette Dam")
  river     USGS National Hydrography Dataset flowline (Ocmulgee River) and OpenStreetMap's river area
            (relation 136608), islands and ponds
  slope     Federal Interagency Nature-like Fishway Passage Design Guidelines (NOAA, 2016) and USFWS Fish Passage
            Engineering Design Criteria (2019): maximum fishway slope 1:30 for American shad
With --osm (an Overpass JSON of natural=water, the river relation and the dam in 33.095,-83.805,33.118,-83.782) it
checks that the channel stays on land, more than 12 m from the river and the pond, except where it meets the water.
"""
import json
import math
import os
import sys

LAT0, LON0 = 33.106, -83.795                  # local origin (metres east x, north y)
KX = 111320 * math.cos(math.radians(LAT0))
KY = 111320.0
DROP_M = 20 * 0.3048                            # the dam's height (NID), the water the bypass has to climb
# the channel's centre line: control points in metres from the origin, entrance (in the water below the dam,
# east channel) to exit (in the reservoir above the dam)
CONTROL = [(280, -450), (295, -440), (330, -400), (318, -330), (365, -270), (340, -200), (292, -140), (312, -70),
           (282, -10), (300, 55), (262, 105), (228, 140), (182, 158), (150, 164), (128, 166)]
POOLS = [26, 52, 78, 104]                       # resting pools (point index), wider and deeper
STOPS = [("the pool below the dam, where fish gather", (90, -60)),
         ("the bypass entrance on the east bank", "entrance"),
         ("the bend through the floodplain", "middle"),
         ("the bypass exit above the dam", "exit"),
         ("the dam face (1921)", (0, 0))]

def ll(x, y):
    return (LAT0 + y / KY, LON0 + x / KX)

def catmull(P, n=24):
    out = []
    P = [P[0]] + P + [P[-1]]
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t * t
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t ** 3) for j in (0, 1)))
    out.append(P[-2])
    return out

def resample(pts, step=6.0):
    res, acc = [pts[0]], 0.0
    for a, b in zip(pts, pts[1:]):
        d = math.dist(a, b)
        while acc + d >= step:
            t = (step - acc) / d
            a = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
            d = math.dist(a, b)
            acc = 0.0
            res.append(a)
        acc += d
    res.append(pts[-1])
    return res

def osm_check(path, res):
    o = json.load(open(path))
    def pip(pt, poly):
        y, x = pt; c = False
        for i in range(len(poly)):
            y1, x1 = poly[i]; y2, x2 = poly[(i + 1) % len(poly)]
            if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
                c = not c
        return c
    ponds, river, isl = [], [], []
    for e in o["elements"]:
        t = e.get("tags", {})
        if e["type"] == "way" and t.get("natural") == "water":
            ponds.append([(p["lat"], p["lon"]) for p in e["geometry"]])
        if e["type"] == "relation":
            segs = [[(p["lat"], p["lon"]) for p in m["geometry"]] for m in e["members"] if m["role"] == "outer" and "geometry" in m]
            isl += [[(p["lat"], p["lon"]) for p in m["geometry"]] for m in e["members"] if m["role"] == "inner" and "geometry" in m]
            while segs:
                r = segs.pop(0)
                grew = True
                while grew and r[0] != r[-1]:
                    grew = False
                    for i, s in enumerate(segs):
                        if s[0] == r[-1]: r += s[1:]; segs.pop(i); grew = True; break
                        if s[-1] == r[-1]: r += s[::-1][1:]; segs.pop(i); grew = True; break
                river.append(r)
    def wet(x, y):
        p = ll(x, y)
        return any(pip(p, q) for q in ponds) or (any(pip(p, q) for q in river) and not any(pip(p, q) for q in isl))
    bad = []
    for i, (x, y) in enumerate(res):
        if 5 < i < len(res) - 6:        # the ends reach into the water
            near = any(wet(x + 12 * math.cos(a), y + 12 * math.sin(a)) for a in [k * math.pi / 4 for k in range(8)])
            if wet(x, y) or near:
                bad.append(i)
    ends = (wet(*res[0]), wet(*res[-1]))
    print("OSM check: %s; entrance in the water: %s, exit in the water: %s" % ("on land" if not bad else "too close to water at %s" % bad, ends[0], ends[1]))
    return not bad and all(ends)

def main():
    res = resample(catmull(CONTROL))
    length = sum(math.dist(a, b) for a, b in zip(res, res[1:]))
    ok = True
    if "--osm" in sys.argv:
        ok = osm_check(sys.argv[sys.argv.index("--osm") + 1], res)
    where = {"entrance": res[4], "middle": res[len(res) // 2], "exit": res[-5]}
    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           "<!-- Written by tools/make_fishway.py; do not edit by hand. Sources are in that tool. -->",
           "<PropertyList>",
           "  <site>",
           "    <name>Juliette Dam, Ocmulgee River, Georgia</name>",
           '    <lat type="double">33.10613</lat><lon type="double">-83.79490</lon>',
           '    <height-ft type="double">20</height-ft><year type="int">1921</year>',
           "    <nid>GA04979, GA03019</nid>",
           "  </site>",
           '  <length-m type="double">%.0f</length-m>' % length,
           '  <drop-m type="double">%.2f</drop-m>' % DROP_M,
           '  <slope-limit type="double">%.4f</slope-limit>' % (1 / 30),
           '  <width-m type="double">6</width-m><pool-width-m type="double">20</pool-width-m>',
           '  <trail-offset-m type="double">12</trail-offset-m><trail-width-m type="double">2.4</trail-width-m>',
           '  <photo-range-m type="double">1200</photo-range-m><photo-size-m type="double">40</photo-size-m>',
           '  <photo-agl-ft type="double">2000</photo-agl-ft>']
    for name, p in STOPS:
        x, y = where[p] if isinstance(p, str) else p
        lat, lon = ll(x, y)
        out.append('  <stop><name>%s</name><lat type="double">%.6f</lat><lon type="double">%.6f</lon></stop>' % (name, lat, lon))
    for i in POOLS:
        out.append('  <pool type="int">%d</pool>' % i)
    for x, y in res:
        lat, lon = ll(x, y)
        out.append('  <p><lat type="double">%.7f</lat><lon type="double">%.7f</lon></p>' % (lat, lon))
    out.append("</PropertyList>")
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "fishway.xml")
    with open(path, "w") as fh:
        fh.write("\n".join(out) + "\n")
    print("wrote %s: %d points, %.0f m, slope 1:%.0f (limit 1:30)" % (path, len(res), length, length / DROP_M))
    return 0 if ok else 1

if __name__ == "__main__":
    sys.exit(main())
