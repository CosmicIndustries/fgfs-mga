#!/usr/bin/env python3
"""Stand-in building footprints for the bench (not real data): a street of 12 houses facing east-west,
a store, and a 6-storey building, around LAT LON. One GeoJSON feature per line, like Microsoft's file."""
import json, math, sys

lat0, lon0 = float(sys.argv[1]), float(sys.argv[2])
R = 6378137.0


def ll(e, n):
    return [lon0 + math.degrees(e / (R * math.cos(math.radians(lat0)))), lat0 + math.degrees(n / R)]


def box(e, n, w, d, bearing):
    a = math.radians(bearing)
    ue, un, ve, vn = math.sin(a), math.cos(a), math.sin(a + math.pi / 2), math.cos(a + math.pi / 2)
    ring = [ll(e + ue * w * su + ve * d * sv, n + un * w * su + vn * d * sv)
            for su, sv in ((-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5), (-0.5, -0.5))]
    return {"type": "Feature", "properties": {}, "geometry": {"type": "Polygon", "coordinates": [ring]}}


feats = [box(-120 + 22 * k, 0, 14, 10, 90) for k in range(12)]       # houses, long side east-west
feats.append(box(-60, 80, 45, 30, 90))                                # store
feats.append(box(80, 90, 30, 30, 0))                                  # a bigger square building
for f in feats:
    print(json.dumps(f) + ",")
