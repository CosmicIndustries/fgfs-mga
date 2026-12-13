"""Bounded geospatial tile-request planner for high-altitude FlightGear scenery.

This module plans tile requests; it does not download, render or mutate FlightGear
scenery. It uses a regular geographic tile matrix as an interoperable planning
index. Production ingestion can map the resulting keys to FlightGear scenery
tiles, COG/GeoTIFF, COPC/LAZ, DEM/DSM and semantic world assets.

The planning horizon is constrained by Earth curvature and, when supplied,
atmospheric visibility and the loaded-world range. A wide geometric horizon is
not interpreted as clear weather or as a guarantee that tiles exist.
"""
from __future__ import annotations

from dataclasses import dataclass
import math
from typing import Iterable, Sequence

MEAN_EARTH_RADIUS_M = 6_371_008.8

BASE_LAYERS = (
    "terrain-global-low-resolution",
    "imagery-global-low-resolution",
    "landcover-global",
    "hydrography-global",
)
AOI_LAYERS = (
    "elevation-aoi",
    "imagery-aoi",
    "surface-materials-aoi",
    "semantic-buildings-roads-vegetation",
)


def _finite(name: str, value: float) -> float:
    if isinstance(value, bool):
        raise ValueError(f"{name} must be numeric")
    result = float(value)
    if not math.isfinite(result):
        raise ValueError(f"{name} must be finite")
    return result


def _positive(name: str, value: float) -> float:
    result = _finite(name, value)
    if result <= 0.0:
        raise ValueError(f"{name} must be greater than zero")
    return result


def _latitude(name: str, value: float) -> float:
    result = _finite(name, value)
    if not -90.0 <= result <= 90.0:
        raise ValueError(f"{name} must be in [-90, 90]")
    return result


def _longitude(name: str, value: float) -> float:
    result = _finite(name, value)
    if not -180.0 <= result <= 180.0:
        raise ValueError(f"{name} must be in [-180, 180]")
    return result


def _wrap_longitude(value: float) -> float:
    wrapped = (value + 180.0) % 360.0 - 180.0
    return -180.0 if wrapped == 180.0 else wrapped


def _central_angle_rad(
    lat1_deg: float, lon1_deg: float, lat2_deg: float, lon2_deg: float
) -> float:
    p1, p2 = math.radians(lat1_deg), math.radians(lat2_deg)
    dl = math.radians(_wrap_longitude(lon2_deg - lon1_deg))
    cosine = (
        math.sin(p1) * math.sin(p2)
        + math.cos(p1) * math.cos(p2) * math.cos(dl)
    )
    return math.acos(max(-1.0, min(1.0, cosine)))


def _initial_bearing_deg(
    lat1_deg: float, lon1_deg: float, lat2_deg: float, lon2_deg: float
) -> float:
    p1, p2 = math.radians(lat1_deg), math.radians(lat2_deg)
    dl = math.radians(_wrap_longitude(lon2_deg - lon1_deg))
    y = math.sin(dl) * math.cos(p2)
    x = (
        math.cos(p1) * math.sin(p2)
        - math.sin(p1) * math.cos(p2) * math.cos(dl)
    )
    return math.degrees(math.atan2(y, x)) % 360.0


def _bearing_difference_deg(a: float, b: float) -> float:
    return abs((a - b + 180.0) % 360.0 - 180.0)


def _slant_range_for_central_angle_m(height_m: float, central_angle_rad: float) -> float:
    radius = MEAN_EARTH_RADIUS_M
    observer_radius = radius + height_m
    cosine = math.cos(central_angle_rad)
    return math.sqrt(max(
        0.0,
        radius * radius + observer_radius * observer_radius
        - 2.0 * radius * observer_radius * cosine,
    ))


def _central_angle_for_slant_range_rad(height_m: float, slant_range_m: float) -> float:
    radius = MEAN_EARTH_RADIUS_M
    observer_radius = radius + height_m
    numerator = (
        radius * radius + observer_radius * observer_radius
        - slant_range_m * slant_range_m
    )
    denominator = 2.0 * radius * observer_radius
    cosine = max(-1.0, min(1.0, numerator / denominator))
    return math.acos(cosine)


@dataclass(frozen=True)
class Observer:
    latitude_deg: float
    longitude_deg: float
    height_agl_m: float

    def __post_init__(self) -> None:
        object.__setattr__(self, "latitude_deg", _latitude("latitude_deg", self.latitude_deg))
        object.__setattr__(self, "longitude_deg", _longitude("longitude_deg", self.longitude_deg))
        height = _finite("height_agl_m", self.height_agl_m)
        if height < 0.0:
            raise ValueError("height_agl_m must be non-negative")
        object.__setattr__(self, "height_agl_m", height)


@dataclass(frozen=True)
class View:
    heading_deg: float = 0.0
    horizontal_fov_deg: float = 120.0
    horizontal_pixels: int = 1920

    def __post_init__(self) -> None:
        heading = _finite("heading_deg", self.heading_deg) % 360.0
        fov = _positive("horizontal_fov_deg", self.horizontal_fov_deg)
        if fov > 360.0:
            raise ValueError("horizontal_fov_deg must be <= 360")
        if isinstance(self.horizontal_pixels, bool) or self.horizontal_pixels < 64:
            raise ValueError("horizontal_pixels must be an integer >= 64")
        object.__setattr__(self, "heading_deg", heading)
        object.__setattr__(self, "horizontal_fov_deg", fov)


@dataclass(frozen=True)
class GeoBounds:
    """Geographic AOI bounds. west_deg > east_deg denotes antimeridian wrap."""

    south_deg: float
    north_deg: float
    west_deg: float
    east_deg: float
    name: str = "aoi"

    def __post_init__(self) -> None:
        south = _latitude("south_deg", self.south_deg)
        north = _latitude("north_deg", self.north_deg)
        west = _longitude("west_deg", self.west_deg)
        east = _longitude("east_deg", self.east_deg)
        if north <= south:
            raise ValueError("AOI north_deg must exceed south_deg")
        if west == east:
            raise ValueError("AOI longitude span must be non-zero")
        if not self.name.strip():
            raise ValueError("AOI name must not be empty")


@dataclass(frozen=True, order=True)
class GeoTileKey:
    level: int
    row: int
    col: int


@dataclass(frozen=True)
class WorldTileRequest:
    key: GeoTileKey
    center_latitude_deg: float
    center_longitude_deg: float
    center_slant_range_m: float
    projected_tile_width_px: float
    request_class: str
    layers: tuple[str, ...]
    aoi_names: tuple[str, ...]
    priority_rank: int


@dataclass(frozen=True)
class WorldTilePlan:
    observer: Observer
    view: View
    geometric_horizon_slant_m: float
    usable_slant_range_m: float
    horizon_central_angle_deg: float
    selected_tile_count: int
    budget_truncated: bool
    requests: tuple[WorldTileRequest, ...]


def _tile_bounds(level: int, row: int, col: int) -> tuple[float, float, float, float]:
    rows = 2 ** level
    cols = 2 ** (level + 1)
    lat_step = 180.0 / rows
    lon_step = 360.0 / cols
    south = -90.0 + row * lat_step
    north = south + lat_step
    west = -180.0 + col * lon_step
    east = west + lon_step
    return south, north, west, east


def _tile_center(level: int, row: int, col: int) -> tuple[float, float]:
    south, north, west, east = _tile_bounds(level, row, col)
    return (south + north) * 0.5, (west + east) * 0.5


def _tile_angular_radius(
    observer: Observer, level: int, row: int, col: int
) -> float:
    south, north, west, east = _tile_bounds(level, row, col)
    center_lat, center_lon = _tile_center(level, row, col)
    return max(
        _central_angle_rad(center_lat, center_lon, lat, lon)
        for lat in (south, north)
        for lon in (west, east)
    )


def _longitude_intervals(west: float, east: float) -> tuple[tuple[float, float], ...]:
    if west <= east:
        return ((west, east),)
    return ((west, 180.0), (-180.0, east))


def _tile_intersects_aoi(
    south: float, north: float, west: float, east: float, aoi: GeoBounds
) -> bool:
    if north < aoi.south_deg or south > aoi.north_deg:
        return False
    tile_intervals = _longitude_intervals(west, east)
    aoi_intervals = _longitude_intervals(aoi.west_deg, aoi.east_deg)
    return any(
        max(tile_west, aoi_west) <= min(tile_east, aoi_east)
        for tile_west, tile_east in tile_intervals
        for aoi_west, aoi_east in aoi_intervals
    )


def plan_world_tiles(
    observer: Observer,
    view: View,
    *,
    level: int,
    high_resolution_areas: Sequence[GeoBounds] = (),
    atmospheric_visibility_m: float | None = None,
    streamed_world_range_m: float | None = None,
    max_requests: int = 4096,
) -> WorldTilePlan:
    """Prioritize global horizon tiles and explicit high-resolution AOIs.

    The six-level-independent regular lat/lon matrix is only an indexing
    contract; source readers should map its keys to their chosen storage scheme.
    The camera sector is conservative: a tile is included if its center or
    angular footprint intersects the view cone and usable surface horizon.
    """
    if isinstance(level, bool) or level < 0 or level > 12:
        raise ValueError("level must be an integer from 0 through 12")
    if isinstance(max_requests, bool) or max_requests < 1:
        raise ValueError("max_requests must be positive")

    height = observer.height_agl_m
    radius = MEAN_EARTH_RADIUS_M
    geometric_range = math.sqrt(height * (2.0 * radius + height))
    usable_range = geometric_range
    if atmospheric_visibility_m is not None:
        usable_range = min(
            usable_range, _positive("atmospheric_visibility_m", atmospheric_visibility_m)
        )
    if streamed_world_range_m is not None:
        usable_range = min(
            usable_range, _positive("streamed_world_range_m", streamed_world_range_m)
        )

    horizon_angle = _central_angle_for_slant_range_rad(height, usable_range)
    horizon_deg = math.degrees(horizon_angle)

    lat0 = observer.latitude_deg
    lon0 = observer.longitude_deg
    lat_min = max(-90.0, lat0 - horizon_deg)
    lat_max = min(90.0, lat0 + horizon_deg)
    rows = 2 ** level
    cols = 2 ** (level + 1)
    lat_step = 180.0 / rows
    lon_step = 360.0 / cols

    row_min = max(0, min(rows - 1, int(math.floor((lat_min + 90.0) / lat_step))))
    row_max = max(0, min(rows - 1, int(math.floor((lat_max + 90.0 - 1e-12) / lat_step))))

    reaches_pole = lat_min <= -90.0 or lat_max >= 90.0
    cos_lat = max(1e-12, abs(math.cos(math.radians(lat0))))
    if reaches_pole:
        col_indices = range(cols)
    else:
        sin_ratio = max(
            -1.0, min(1.0, math.sin(horizon_angle) / cos_lat)
        )
        lon_span = math.degrees(math.asin(abs(sin_ratio)))
        raw_west, raw_east = lon0 - lon_span, lon0 + lon_span
        if raw_west < -180.0:
            intervals = ((raw_west + 360.0, 180.0), (-180.0, raw_east))
        elif raw_east >= 180.0:
            intervals = ((raw_west, 180.0), (-180.0, raw_east - 360.0))
        else:
            intervals = ((raw_west, raw_east),)
        candidates: set[int] = set()
        for west, east in intervals:
            c0 = max(0, min(cols - 1, int(math.floor((west + 180.0) / lon_step))))
            c1 = max(0, min(cols - 1, int(math.floor((east + 180.0 - 1e-12) / lon_step))))
            candidates.update(range(c0, c1 + 1))
        col_indices = sorted(candidates)

    candidate_count = (row_max - row_min + 1) * len(col_indices)
    if candidate_count > max_requests * 64:
        raise RuntimeError(
            f"tile candidate window {candidate_count} exceeds safety ceiling "
            f"{max_requests * 64}; select a coarser tile level"
        )

    candidates: list[tuple[bool, float, GeoTileKey, float, float, float, float, tuple[str, ...]]] = []
    half_fov = view.horizontal_fov_deg * 0.5
    pixel_angle_deg = view.horizontal_fov_deg / view.horizontal_pixels

    for row in range(row_min, row_max + 1):
        for col in col_indices:
            south, north, west, east = _tile_bounds(level, row, col)
            center_lat, center_lon = _tile_center(level, row, col)
            angular_radius = _tile_angular_radius(observer, level, row, col)
            center_angle = _central_angle_rad(
                lat0, lon0, center_lat, center_lon
            )
            if center_angle > horizon_angle + angular_radius:
                continue

            bearing = _initial_bearing_deg(
                lat0, lon0, center_lat, center_lon
            )
            if view.horizontal_fov_deg < 360.0:
                cone_margin = math.degrees(angular_radius)
                if _bearing_difference_deg(bearing, view.heading_deg) > half_fov + cone_margin:
                    continue

            center_slant = _slant_range_for_central_angle_m(height, center_angle)
            if center_slant > usable_range:
                if center_angle - angular_radius > horizon_angle:
                    continue

            aoi_names = tuple(sorted(
                aoi.name for aoi in high_resolution_areas
                if _tile_intersects_aoi(south, north, west, east, aoi)
            ))
            # At each tile's latitude, the longitude cell narrows by cos(lat).
            east_west_angle = lon_step * max(
                0.0, math.cos(math.radians(center_lat))
            )
            tile_width_angle = max(lat_step, east_west_angle)
            projected_width_px = tile_width_angle / max(pixel_angle_deg, 1e-9)
            candidates.append((
                bool(aoi_names),
                center_slant,
                GeoTileKey(level, row, col),
                center_lat,
                center_lon,
                projected_width_px,
                angular_radius,
                aoi_names,
            ))

    # AOI content is promoted, but distance remains the deterministic tiebreaker.
    candidates.sort(key=lambda item: (not item[0], item[1], item[2].row, item[2].col))
    truncated = len(candidates) > max_requests
    selected = candidates[:max_requests]
    requests = []
    for rank, item in enumerate(selected):
        is_aoi, slant, key, center_lat, center_lon, pixel_width, _, aoi_names = item
        layers = BASE_LAYERS + (AOI_LAYERS if is_aoi else ())
        requests.append(WorldTileRequest(
            key=key,
            center_latitude_deg=center_lat,
            center_longitude_deg=center_lon,
            center_slant_range_m=slant,
            projected_tile_width_px=pixel_width,
            request_class="high-resolution-aoi" if is_aoi else "global-coarse",
            layers=layers,
            aoi_names=aoi_names,
            priority_rank=rank,
        ))

    return WorldTilePlan(
        observer=observer,
        view=view,
        geometric_horizon_slant_m=geometric_range,
        usable_slant_range_m=usable_range,
        horizon_central_angle_deg=horizon_deg,
        selected_tile_count=len(requests),
        budget_truncated=truncated,
        requests=tuple(requests),
    )
