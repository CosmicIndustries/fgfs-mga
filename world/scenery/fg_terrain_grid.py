"""Ground heights sampled from FlightGear's own loaded terrain (the fg-terrain-probe add-on).

FlightGear places objects relative to its terrain, so its terrain is the vertical authority
(the osm2city approach). The probe writes `lat,lon,elev_m` rows on a regular grid with
geodinfo(); this module reads them back as a bilinear sampler. Datum label: FG_TERRAIN_DATUM.
"""
from __future__ import annotations

import bisect
import csv
import math
from pathlib import Path

FG_TERRAIN_DATUM = "flightgear-terrain"
FG_TERRAIN_FRAME = "flightgear-wgs84-geodetic"


class TerrainGrid:
    def __init__(self, lats: list[float], lons: list[float], elev: dict[tuple[int, int], float]):
        self.lats, self.lons, self.elev = lats, lons, elev

    @classmethod
    def from_csv(cls, path: str | Path) -> "TerrainGrid":
        rows = []
        with open(path, newline="", encoding="utf-8") as f:
            for r in csv.reader(f):
                if not r or r[0].startswith("#") or r[0] == "lat":
                    continue
                lat, lon, z = float(r[0]), float(r[1]), r[2].strip()
                rows.append((round(lat, 7), round(lon, 7), float(z) if z not in ("", "nan", "nil") else math.nan))
        lats = sorted({r[0] for r in rows})
        lons = sorted({r[1] for r in rows})
        if len(lats) < 2 or len(lons) < 2:
            raise ValueError("terrain grid needs at least 2 x 2 points")
        li = {v: i for i, v in enumerate(lats)}
        oi = {v: i for i, v in enumerate(lons)}
        elev = {(li[a], oi[o]): z for a, o, z in rows}
        if len(elev) != len(lats) * len(lons):
            raise ValueError("terrain grid is not a full regular grid")
        missing = sum(1 for z in elev.values() if math.isnan(z))
        if missing:
            raise ValueError(f"terrain grid has {missing} points FlightGear could not sample (scenery not loaded)")
        return cls(lats, lons, elev)

    def covers(self, lon: float, lat: float) -> bool:
        return self.lats[0] <= lat <= self.lats[-1] and self.lons[0] <= lon <= self.lons[-1]

    def height(self, lon: float, lat: float) -> float:
        if not self.covers(lon, lat):
            raise ValueError(f"({lat:.5f}, {lon:.5f}) is outside the sampled terrain grid")
        i = min(max(bisect.bisect_right(self.lats, lat) - 1, 0), len(self.lats) - 2)
        j = min(max(bisect.bisect_right(self.lons, lon) - 1, 0), len(self.lons) - 2)
        t = (lat - self.lats[i]) / (self.lats[i + 1] - self.lats[i])
        u = (lon - self.lons[j]) / (self.lons[j + 1] - self.lons[j])
        e = self.elev
        return ((1 - t) * (1 - u) * e[(i, j)] + (1 - t) * u * e[(i, j + 1)]
                + t * (1 - u) * e[(i + 1, j)] + t * u * e[(i + 1, j + 1)])

    def sampler(self, projection):
        """A GroundHeightSampler(x, y) in the projection's metres."""
        return lambda x, y: self.height(*projection.inverse(x, y))
