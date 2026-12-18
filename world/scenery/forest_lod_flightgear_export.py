"""Export full-area forest canopy LOD meshes for FlightGear scenery tiles.

The exporter writes ordinary AC3D models plus FlightGear model XML range
animations and OBJECT_STATIC STG entries. It does not modify terrain tiles or
guess vertical datums: the caller must provide ground elevations in the same
vertical reference used by the FlightGear terrain database.
"""
from __future__ import annotations

import binascii
import hashlib
import json
import math
import random
import re
import struct
import zlib
from pathlib import Path
from typing import Callable, Mapping

from forest_lod import DEFAULT_FOREST_LOD_LEVELS, ForestPatch, TileBounds, build_forest_tile
from osm_forest_adapter import load_osm_forest_patches


GroundHeightSampler = Callable[[float, float], float]

LOD_RANGES_M = {
    "far": (25_000.0, 200_000.0),
    "regional": (200_000.0, 650_000.0),
}


def _finite(name: str, value: float) -> float:
    if isinstance(value, bool):
        raise ValueError(f"{name} must be numeric")
    result = float(value)
    if not math.isfinite(result):
        raise ValueError(f"{name} must be finite")
    return result


def _safe_token(value: str) -> str:
    token = re.sub(r"[^A-Za-z0-9_-]+", "_", value).strip("_")
    return token[:24] or "forest"


def _density_keep(seed: int, row: int, col: int, density: float) -> bool:
    if density >= 1.0:
        return True
    if density <= 0.0:
        return False
    payload = f"{seed}:{row}:{col}".encode("ascii")
    sample = int.from_bytes(hashlib.blake2b(payload, digest_size=4).digest(), "big")
    return sample / 4294967296.0 < density


def _png_chunk(kind: bytes, data: bytes) -> bytes:
    return (
        struct.pack(">I", len(data))
        + kind
        + data
        + struct.pack(">I", binascii.crc32(kind + data) & 0xFFFFFFFF)
    )


def _make_canopy_texture(seed: int, size: int = 128) -> bytes:
    """Create a seamless, deterministic canopy texture using only stdlib PNG encoding."""
    rng = random.Random(seed)
    crowns = [
        (rng.randrange(size), rng.randrange(size), rng.uniform(4.0, 13.0),
         rng.uniform(0.65, 1.0))
        for _ in range(90)
    ]
    scanlines = bytearray()
    for y in range(size):
        scanlines.append(0)  # PNG filter: None
        for x in range(size):
            nearest = 2.0
            shade = 0.0
            for cx, cy, radius, brightness in crowns:
                dx = min(abs(x - cx), size - abs(x - cx))
                dy = min(abs(y - cy), size - abs(y - cy))
                distance = math.hypot(dx, dy) / radius
                if distance < nearest:
                    nearest = distance
                    shade = brightness
            noise = rng.uniform(-7.0, 7.0)
            if nearest <= 1.0:
                factor = 0.88 + 0.18 * shade + noise / 255.0
                rgb = (int(35 * factor), int(76 * factor), int(27 * factor))
            else:
                factor = 0.72 + noise / 255.0
                rgb = (int(24 * factor), int(53 * factor), int(21 * factor))
            scanlines.extend((
                max(0, min(255, rgb[0])),
                max(0, min(255, rgb[1])),
                max(0, min(255, rgb[2])),
                255,
            ))

    header = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", header)
        + _png_chunk(b"IDAT", zlib.compress(bytes(scanlines), level=9))
        + _png_chunk(b"IEND", b"")
    )


def _build_ac3d_mesh(
    cells: list[dict],
    *,
    tile_origin_xy: tuple[float, float],
    ground_height: GroundHeightSampler,
    max_faces: int,
    texture_filename: str,
    texture_repeat_m: float = 24.0,
) -> tuple[str, int]:
    origin_x, origin_y = tile_origin_xy
    vertices: list[tuple[float, float, float]] = []
    faces: list[tuple[int, int, int, int, tuple[tuple[float, float], ...]]] = []

    for cell in cells:
        x0, y0, x1, y1 = cell["bounds_m"]
        mask = cell["coverage_mask"]
        if not mask or not mask[0]:
            continue
        rows = len(mask)
        cols = len(mask[0])
        if any(len(line) != cols or any(bit not in "01" for bit in line) for line in mask):
            raise ValueError("coverage_mask must be a rectangular grid of zero/one strings")
        dx = (x1 - x0) / cols
        dy = (y1 - y0) / rows
        height = _finite("canopy_height_m", cell["canopy_height_m"])
        density = _finite("canopy_density", cell["canopy_density"])
        if height <= 0.0 or not 0.0 <= density <= 1.0:
            raise ValueError("canopy height must be positive and density must be in [0, 1]")
        seed = int(cell["seed"])

        for row, line in enumerate(mask):
            for col, bit in enumerate(line):
                if bit != "1" or not _density_keep(seed, row, col, density):
                    continue
                if len(faces) >= max_faces:
                    raise RuntimeError(
                        f"forest mesh exceeds {max_faces} faces; subdivide the scenery tile"
                    )
                sx0 = x0 + col * dx
                sx1 = sx0 + dx
                sy0 = y0 + row * dy
                sy1 = sy0 + dy

                # SimGear converts AC3D coordinates (x, y, z) to its local
                # Z-up frame (x, -z, y). makeZUpFrame uses south/east/up axes,
                # so projected east/north offsets map to AC3D (-north, height, -east).
                corners = (
                    (sx0, sy0),
                    (sx0, sy1),
                    (sx1, sy1),
                    (sx1, sy0),
                )
                base = len(vertices)
                uv = []
                for east_m, north_m in corners:
                    ground = _finite(
                        "ground elevation",
                        ground_height(east_m, north_m),
                    )
                    vertices.append((
                        origin_y - north_m,
                        ground + height,
                        origin_x - east_m,
                    ))
                    uv.append((
                        (east_m - origin_x) / texture_repeat_m,
                        (north_m - origin_y) / texture_repeat_m,
                    ))
                faces.append((base, base + 1, base + 2, base + 3, tuple(uv)))

    if not faces:
        return "", 0

    lines = [
        "AC3Db",
        'MATERIAL "ForestCanopy" rgb 1 1 1 amb 0.8 0.8 0.8 emis 0 0 0 spec 0.05 0.05 0.05 shi 8 trans 0',
        "OBJECT world",
        "kids 1",
        "OBJECT poly",
        'name "ForestCanopy"',
        f'texture "{texture_filename}"',
        "texrep 1 1",
        "crease 30.000000",
        f"numvert {len(vertices)}",
    ]
    lines.extend(f"{x:.4f} {y:.4f} {z:.4f}" for x, y, z in vertices)
    lines.append(f"numsurf {len(faces)}")
    for i0, i1, i2, i3, uv in faces:
        lines.extend(("SURF 0x00", "mat 0", "refs 4"))
        for index, (u, v) in zip((i0, i1, i2, i3), uv):
            lines.append(f"{index} {u:.6f} {v:.6f}")
    lines.append("kids 0")
    return "\n".join(lines) + "\n", len(faces)


def _model_xml(ac_filename: str, minimum_m: float, maximum_m: float) -> str:
    return (
        '<?xml version="1.0"?>\n'
        "<PropertyList>\n"
        f"  <path>{ac_filename}</path>\n"
        "  <animation>\n"
        "    <type>range</type>\n"
        f"    <min-m>{minimum_m:.1f}</min-m>\n"
        f"    <max-m>{maximum_m:.1f}</max-m>\n"
        "  </animation>\n"
        "</PropertyList>\n"
    )


def export_flightgear_forest_tile(
    patch: ForestPatch,
    tile: TileBounds,
    *,
    tile_origin_xy: tuple[float, float],
    tile_origin_lon_lat: tuple[float, float],
    terrain_vertical_datum: str,
    terrain_reference_frame: str,
    ground_height_sampler: GroundHeightSampler | None = None,
    samples_per_axis: int = 8,
    max_faces_per_lod: int = 100_000,
    regional_max_range_m: float = 650_000.0,
) -> dict[str, str | bytes]:
    """Export full-area far/regional canopy meshes as native FlightGear scenery assets.

    The returned files belong in the same Objects tile directory as the target
    STG file. Merge the returned STG fragment into that tile's existing .stg.
    Ground heights must be in FlightGear's terrain vertical datum; this
    exporter performs no vertical-datum conversion.
    """
    if not terrain_vertical_datum.strip() or not terrain_reference_frame.strip():
        raise ValueError("terrain vertical datum and reference frame are required")
    if patch.vertical_datum and patch.vertical_datum != terrain_vertical_datum:
        raise ValueError("forest patch and FlightGear terrain vertical datums differ")
    if patch.vertical_reference_frame and patch.vertical_reference_frame != terrain_reference_frame:
        raise ValueError("forest patch and FlightGear terrain reference frames differ")
    if ground_height_sampler is None:
        if patch.ground_elevation_m is None:
            raise ValueError("provide a ground-height sampler or an explicitly referenced ground elevation")
        if patch.vertical_datum != terrain_vertical_datum:
            raise ValueError("constant ground elevation must use the FlightGear terrain vertical datum")
        if patch.vertical_reference_frame != terrain_reference_frame:
            raise ValueError("constant ground elevation must use the FlightGear terrain reference frame")
        ground_height_sampler = lambda _x, _y: patch.ground_elevation_m

    origin_x = _finite("tile_origin_x", tile_origin_xy[0])
    origin_y = _finite("tile_origin_y", tile_origin_xy[1])
    lon = _finite("tile_origin_longitude", tile_origin_lon_lat[0])
    lat = _finite("tile_origin_latitude", tile_origin_lon_lat[1])
    if not -180.0 <= lon <= 180.0 or not -90.0 <= lat <= 90.0:
        raise ValueError("tile origin longitude/latitude are outside WGS-84 bounds")
    if max_faces_per_lod < 1:
        raise ValueError("max_faces_per_lod must be positive")
    if max(tile.max_x - tile.min_x, tile.max_y - tile.min_y) > 8_000.0:
        raise ValueError("forest mesh tile exceeds 8 km; subdivide before export")
    if not tile.min_x <= origin_x <= tile.max_x or not tile.min_y <= origin_y <= tile.max_y:
        raise ValueError("tile origin projected coordinates must lie inside the tile bounds")
    regional_max = _finite("regional_max_range_m", regional_max_range_m)
    if regional_max <= LOD_RANGES_M["regional"][0]:
        raise ValueError("regional maximum range must exceed 200 km")

    result = build_forest_tile(
        patch, tile,
        levels=tuple(level for level in DEFAULT_FOREST_LOD_LEVELS if level.name in ("far", "regional")),
        samples_per_axis=samples_per_axis,
        max_cells_per_level=max_faces_per_lod,
    )
    if result.get("empty_intersection"):
        return {}

    patch_key = _safe_token(patch.patch_id)
    geometry_identity = hashlib.sha256(
        repr((patch.exterior, patch.holes, patch.canopy_height_m, patch.canopy_density)).encode("utf-8")
    ).hexdigest()[:8]
    digest = hashlib.blake2b(
        f"{patch.patch_id}|{geometry_identity}|{origin_x:.3f}|{origin_y:.3f}|{lon:.7f}|{lat:.7f}".encode("utf-8"),
        digest_size=4,
    ).hexdigest()
    prefix = f"forest_{patch_key}_{digest}"
    texture = _make_canopy_texture(int(digest, 16))

    texture_name = f"{prefix}_canopy.png"
    files: dict[str, str | bytes] = {texture_name: texture}
    stg_lines = []
    face_counts = {}

    for level in ("far", "regional"):
        if level not in result["levels"]:
            continue
        ac_text, face_count = _build_ac3d_mesh(
            result["levels"][level],
            tile_origin_xy=(origin_x, origin_y),
            ground_height=ground_height_sampler,
            max_faces=max_faces_per_lod,
            texture_filename=texture_name,
        )
        if face_count == 0:
            continue
        ac_name = f"{prefix}_{level}.ac"
        xml_name = f"{prefix}_{level}.xml"
        minimum_m, default_maximum_m = LOD_RANGES_M[level]
        maximum_m = regional_max if level == "regional" else default_maximum_m
        files[ac_name] = ac_text
        files[xml_name] = _model_xml(ac_name, minimum_m, maximum_m)
        stg_lines.append(
            f"OBJECT_STATIC {xml_name} {lon:.8f} {lat:.8f} 0.0 0.0 0.0 0.0"
        )
        face_counts[level] = face_count

    if not stg_lines:
        return {}

    files[f"{prefix}.stg.fragment"] = "\n".join(stg_lines) + "\n"
    files[f"{prefix}.forest.json"] = json.dumps({
        "schema_version": "1.0.0",
        "patch_id": patch.patch_id,
        "crs": patch.crs,
        "tile_origin_lon_lat": [lon, lat],
        "tile_origin_xy": [origin_x, origin_y],
        "terrain_vertical_datum": terrain_vertical_datum,
        "terrain_reference_frame": terrain_reference_frame,
        "canopy_height_m": patch.canopy_height_m,
        "canopy_height_source": patch.canopy_height_source,
        "canopy_density": patch.canopy_density,
        "canopy_density_source": patch.canopy_density_source,
        "landcover_source": patch.landcover_source,
        "faces_per_lod": face_counts,
        "coverage_mode": "full-area-interior-mesh",
        "stg_placement": "OBJECT_STATIC",
    }, indent=2) + "\n"
    return files


def write_flightgear_forest_tile(
    output_dir: str | Path,
    stg_filename: str,
    patch: ForestPatch,
    tile: TileBounds,
    **kwargs,
) -> dict[str, str | bytes]:
    """Write assets first, then atomically append non-duplicate OBJECT_STATIC entries."""
    directory = Path(output_dir)
    if not stg_filename or Path(stg_filename).name != stg_filename:
        raise ValueError("stg_filename must be a file name in the output tile directory")
    files = export_flightgear_forest_tile(patch, tile, **kwargs)
    if not files:
        return {}

    directory.mkdir(parents=True, exist_ok=True)
    for filename, content in files.items():
        if filename.endswith(".stg.fragment"):
            continue
        path = directory / filename
        if isinstance(content, bytes):
            path.write_bytes(content)
        else:
            path.write_text(content, encoding="utf-8")

    fragment = next(
        content for name, content in files.items() if name.endswith(".stg.fragment")
    )
    assert isinstance(fragment, str)
    stg_path = directory / stg_filename
    existing = stg_path.read_text(encoding="utf-8") if stg_path.exists() else ""
    new_lines = [line for line in fragment.splitlines() if line not in existing.splitlines()]
    if new_lines:
        prefix = "" if not existing or existing.endswith("\n") else "\n"
        temporary_stg = stg_path.with_name(stg_path.name + ".tmp")
        temporary_stg.write_text(
            existing + prefix + "\n".join(new_lines) + "\n",
            encoding="utf-8",
        )
        temporary_stg.replace(stg_path)
    return files


def write_osm_forest_geojson_tile(
    output_dir: str | Path,
    stg_filename: str,
    geojson: Mapping,
    tile: TileBounds,
    *,
    target_crs: str,
    project_xy: Callable[[float, float], tuple[float, float]],
    tile_origin_xy: tuple[float, float],
    tile_origin_lon_lat: tuple[float, float],
    terrain_vertical_datum: str,
    terrain_reference_frame: str,
    ground_height_sampler: GroundHeightSampler,
    default_canopy_height_m: float = 18.0,
    samples_per_axis: int = 8,
    max_faces_per_lod: int = 100_000,
    regional_max_range_m: float = 650_000.0,
) -> dict[str, str | bytes]:
    """Convert OSM GeoJSON forest polygons and write their FlightGear tile assets.

    The caller supplies a real projected-coordinate transform and a terrain
    height sampler in FlightGear's vertical reference. Unmeasured OSM canopy
    defaults remain labelled as visual defaults in the generated metadata.
    """
    patches = load_osm_forest_patches(
        geojson,
        target_crs=target_crs,
        project_xy=project_xy,
        default_canopy_height_m=default_canopy_height_m,
    )
    output: dict[str, str | bytes] = {}
    for patch in patches:
        files = write_flightgear_forest_tile(
            output_dir,
            stg_filename,
            patch,
            tile,
            tile_origin_xy=tile_origin_xy,
            tile_origin_lon_lat=tile_origin_lon_lat,
            terrain_vertical_datum=terrain_vertical_datum,
            terrain_reference_frame=terrain_reference_frame,
            ground_height_sampler=ground_height_sampler,
            samples_per_axis=samples_per_axis,
            max_faces_per_lod=max_faces_per_lod,
            regional_max_range_m=regional_max_range_m,
        )
        output.update(files)
    return output
