#!/usr/bin/env python3
"""Put OSM-tagged forest polygons into FlightGear as far/regional canopy objects (fgfs-mga).

    python3 fgfs_mga_forest.py FORESTS.geojson TERRAIN.csv OUT_SCENERY_DIR [--source TEXT]

FORESTS.geojson  landuse=forest / natural=wood polygons (from OSM, or from ArcGIS data turned into OSM
                 tags with arcgis_to_osm.py). Licence and source go in --source; they are written into
                 every tile's .forest.json.
TERRAIN.csv      lat,lon,elev_m from the fg-terrain-probe add-on (FlightGear's own loaded terrain), so
                 the canopy sits on the ground FlightGear draws.
OUT_SCENERY_DIR  a FlightGear scenery folder, e.g. ~/.fgfs/fgfs-mga-scenery; objects go in
                 Objects/<w090n30/w084n32>/<tile index>.stg like any scenery object.

Only the part of the forests inside the terrain grid is exported. Each FlightGear tile is split into
pieces of at most 8 km (the exporter's limit). The far canopy shows from 25 to 200 km away, the
regional one from 200 to 650 km: they are for high-altitude flight; near forests stay FlightGear's own
random trees. Standard library only.
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fg_terrain_grid import FG_TERRAIN_DATUM, FG_TERRAIN_FRAME, TerrainGrid  # noqa: E402
from fg_tiles import LocalProjection, buckets_in  # noqa: E402
from forest_lod import TileBounds  # noqa: E402
from forest_lod_flightgear_export import write_osm_forest_geojson_tile  # noqa: E402

MAX_PIECE_M = 8_000.0


def _rings(geometry):
    if geometry.get("type") == "Polygon":
        yield from geometry["coordinates"]
    elif geometry.get("type") == "MultiPolygon":
        for poly in geometry["coordinates"]:
            yield from poly


def feature_bbox(feature):
    pts = [p for ring in _rings(feature.get("geometry") or {}) for p in ring]
    if not pts:
        return None
    return (min(p[0] for p in pts), min(p[1] for p in pts), max(p[0] for p in pts), max(p[1] for p in pts))


def _overlaps(a, b):
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def export(geojson: dict, grid: TerrainGrid, out_dir: Path, source: str = "") -> dict:
    feats = [f for f in geojson.get("features", []) if f.get("type") == "Feature"]
    tagged = [f for f in feats if (f.get("properties") or {}).get("landuse") == "forest"
              or (f.get("properties") or {}).get("natural") == "wood"]
    boxes = [(f, feature_bbox(f)) for f in tagged]
    boxes = [(f, b) for f, b in boxes if b]
    if not boxes:
        return {"tiles": 0, "pieces": 0, "files": 0, "skipped_features": len(feats)}
    grid_box = (grid.lons[0], grid.lats[0], grid.lons[-1], grid.lats[-1])
    all_box = (min(b[0] for _, b in boxes), min(b[1] for _, b in boxes),
               max(b[2] for _, b in boxes), max(b[3] for _, b in boxes))
    area = (max(all_box[0], grid_box[0]), max(all_box[1], grid_box[1]),
            min(all_box[2], grid_box[2]), min(all_box[3], grid_box[3]))
    if area[2] <= area[0] or area[3] <= area[1]:
        raise ValueError("the forests are outside the sampled terrain grid")
    tiles = pieces = files = 0
    metas = []
    for bucket in buckets_in(*area):
        west, south = max(bucket.west, area[0]), max(bucket.south, area[1])
        east, north = min(bucket.east, area[2]), min(bucket.north, area[3])
        if east <= west or north <= south:
            continue
        proj = LocalProjection(*bucket.center)
        x0, y0 = proj.forward(west, south)
        x1, y1 = proj.forward(east, north)
        nx = max(1, math.ceil((x1 - x0) / MAX_PIECE_M - 1e-9))
        ny = max(1, math.ceil((y1 - y0) / MAX_PIECE_M - 1e-9))
        obj_dir = out_dir / "Objects" / bucket.base_path()
        wrote_tile = False
        for i in range(nx):
            for j in range(ny):
                bx0, bx1 = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
                by0, by1 = y0 + (y1 - y0) * j / ny, y0 + (y1 - y0) * (j + 1) / ny
                lo = proj.inverse(bx0, by0)
                hi = proj.inverse(bx1, by1)
                piece_box = (lo[0], lo[1], hi[0], hi[1])
                sub = [f for f, b in boxes if _overlaps(b, piece_box)]
                if not sub:
                    continue
                ox, oy = (bx0 + bx1) / 2.0, (by0 + by1) / 2.0
                written = write_osm_forest_geojson_tile(
                    obj_dir, f"{bucket.index}.stg", {"type": "FeatureCollection", "features": sub},
                    TileBounds(bx0, by0, bx1, by1),
                    target_crs=proj.crs, project_xy=proj.forward,
                    tile_origin_xy=(ox, oy), tile_origin_lon_lat=proj.inverse(ox, oy),
                    terrain_vertical_datum=FG_TERRAIN_DATUM, terrain_reference_frame=FG_TERRAIN_FRAME,
                    ground_height_sampler=grid.sampler(proj))
                if written:
                    pieces += 1
                    wrote_tile = True
                    files += len(written)
                    metas += [obj_dir / n for n in written if n.endswith(".forest.json")]
        tiles += wrote_tile
    if source:
        for meta in metas:
            data = json.loads(meta.read_text(encoding="utf-8"))
            if data.get("data_source") != source:
                data["data_source"] = source
                meta.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    return {"tiles": tiles, "pieces": pieces, "files": files, "skipped_features": len(feats) - len(tagged)}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("geojson")
    ap.add_argument("terrain_csv")
    ap.add_argument("out_scenery_dir")
    ap.add_argument("--source", default="", help="data source and licence, e.g. 'OpenStreetMap contributors, ODbL'")
    a = ap.parse_args(argv)
    geo = json.loads(Path(a.geojson).read_text(encoding="utf-8"))
    info = export(geo, TerrainGrid.from_csv(a.terrain_csv), Path(a.out_scenery_dir).expanduser(), a.source)
    print(f"forest canopy: {info['pieces']} pieces in {info['tiles']} FlightGear tiles, {info['files']} files; "
          f"{info['skipped_features']} features were not forest/wood")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
