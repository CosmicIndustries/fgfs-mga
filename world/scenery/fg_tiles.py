"""FlightGear scenery tile (SGBucket) maths and a local metre projection, standard library only.

Mirrors simgear/bucket/newbucket.cxx (SimGear 2024.1): the tile index and Objects/ path that a
generated object must go into so FlightGear loads it with that tile.
"""
from __future__ import annotations

import math
from dataclasses import dataclass

EARTH_R = 6371008.8
_EPS = 1e-7


def bucket_span(lat: float) -> float:
    a = abs(lat)
    if a >= 89.0:
        return 12.0
    if a >= 86.0:
        return 4.0
    if a >= 83.0:
        return 2.0
    if a >= 76.0:
        return 1.0
    if a >= 62.0:
        return 0.5
    if a >= 22.0:
        return 0.25
    return 0.125


@dataclass(frozen=True)
class Bucket:
    lon: int     # floor longitude (or start of a wide polar bucket)
    lat: int     # floor latitude
    x: int
    y: int
    span: float  # width in degrees of longitude

    @property
    def index(self) -> int:
        return ((self.lon + 180) << 14) + ((self.lat + 90) << 6) + (self.y << 3) + self.x

    @property
    def west(self) -> float:
        return self.lon + self.x * self.span if self.span <= 1.0 else float(self.lon)

    @property
    def south(self) -> float:
        return self.lat + self.y / 8.0

    @property
    def east(self) -> float:
        return self.west + self.span

    @property
    def north(self) -> float:
        return self.south + 0.125

    @property
    def center(self) -> tuple[float, float]:
        """(lon, lat)"""
        return (self.west + self.east) / 2.0, (self.south + self.north) / 2.0

    def base_path(self) -> str:
        """e.g. 'w090n30/w084n32' (Terrain/ and Objects/ subfolder)."""
        top_lon = math.floor(self.lon / 10.0) * 10
        top_lat = math.floor(self.lat / 10.0) * 10
        h1, p1 = ("e" if top_lon >= 0 else "w"), ("n" if top_lat >= 0 else "s")
        h2, p2 = ("e" if self.lon >= 0 else "w"), ("n" if self.lat >= 0 else "s")
        return f"{h1}{abs(top_lon):03d}{p1}{abs(top_lat):02d}/{h2}{abs(self.lon):03d}{p2}{abs(self.lat):02d}"


def bucket_at(lon: float, lat: float) -> Bucket:
    span = bucket_span(lat)
    diff = lon - int(lon)
    blon = int(lon) if (lon >= 0 or abs(diff) < _EPS) else int(lon) - 1
    if span <= 1.0:
        x = int((lon - blon) / span)
    else:
        blon = int(int(blon / span) * span) if lon >= 0 else int(int((blon + 1) / span) * span - span)
        blon = max(blon, -180)
        x = 0
    diff = lat - int(lat)
    blat = int(lat) if (lat >= 0 or abs(diff) < _EPS) else int(lat) - 1
    y = int((lat - blat) * 8)
    return Bucket(blon, blat, x, y, span)


def buckets_in(west: float, south: float, east: float, north: float) -> list[Bucket]:
    """Every bucket that a lon/lat box touches (no antimeridian crossing)."""
    if east <= west or north <= south:
        raise ValueError("empty box")
    out, seen = [], set()
    lat = south
    while lat < north + 1e-12:
        lon = west
        while lon < east + 1e-12:
            b = bucket_at(min(lon, east - 1e-9), min(lat, north - 1e-9))
            if b.index not in seen:
                seen.add(b.index)
                out.append(b)
            lon = b.east + 1e-9 if b.east > lon else lon + b.span
        lat = math.floor(lat * 8 + 1e-9) / 8.0 + 0.125 + 1e-9
    return out


@dataclass(frozen=True)
class LocalProjection:
    """Equirectangular metres about (lon0, lat0): good to a few cm across one ~25 km tile."""
    lon0: float
    lat0: float

    @property
    def crs(self) -> str:
        return f"local-equirectangular-metres:{self.lat0:.6f},{self.lon0:.6f}"

    def forward(self, lon: float, lat: float) -> tuple[float, float]:
        return (math.radians(lon - self.lon0) * EARTH_R * math.cos(math.radians(self.lat0)),
                math.radians(lat - self.lat0) * EARTH_R)

    def inverse(self, x: float, y: float) -> tuple[float, float]:
        return (self.lon0 + math.degrees(x / (EARTH_R * math.cos(math.radians(self.lat0)))),
                self.lat0 + math.degrees(y / EARTH_R))
