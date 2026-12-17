#!/usr/bin/env python3
"""ArcGIS feature data to OSM-tagged GeoJSON (fgfs-mga), for fgfs_mga_forest.py and other OSM tools.

    python3 arcgis_to_osm.py INPUT.json --field NAME --map "VALUE=key:val,key:val" [--map ...]
                             --source "who made it, licence" -o OUT.geojson
    python3 arcgis_to_osm.py --url https://HOST/arcgis/rest/services/.../FeatureServer/0 \\
                             --bbox WEST,SOUTH,EAST,NORTH --field ... --map ... --source ... -o OUT.geojson

INPUT.json is what an ArcGIS REST layer's query returns, either `f=geojson` or Esri JSON (`f=json`,
polygon "rings"; clockwise rings are outer boundaries, counter-clockwise rings are holes in them).
--url fetches that query for a box itself (paged, outSR=4326). Each feature whose --field value is in a
--map gets exactly those OSM tags (plus source=...); the rest are left out. Only use layers whose
licence lets you reuse the data (put it in --source; it is kept with every feature and in the output).
Standard library only.
"""
from __future__ import annotations

import argparse
import json
import sys
import urllib.parse
import urllib.request
from pathlib import Path


def ring_area2(ring) -> float:
    """Twice the signed area (shoelace); negative = clockwise."""
    return sum(ring[i][0] * ring[(i + 1) % len(ring)][1] - ring[(i + 1) % len(ring)][0] * ring[i][1]
               for i in range(len(ring)))


def _inside(pt, ring) -> bool:
    x, y, inside = pt[0], pt[1], False
    for i in range(len(ring)):
        (x1, y1), (x2, y2) = ring[i][:2], ring[(i + 1) % len(ring)][:2]
        if (y1 > y) != (y2 > y) and x < (x2 - x1) * (y - y1) / (y2 - y1) + x1:
            inside = not inside
    return inside


def esri_rings_to_geometry(rings):
    """Esri polygon rings -> GeoJSON Polygon/MultiPolygon (outer rings CCW, holes CW as RFC 7946 asks)."""
    outers, holes = [], []
    for r in rings:
        r = [list(p[:2]) for p in r]
        if len(r) < 4:
            continue
        (outers if ring_area2(r) < 0 else holes).append(r)   # Esri: outer rings are clockwise
    polys = [[list(reversed(o))] for o in outers]
    for h in holes:
        for poly, o in zip(polys, outers):
            if _inside(h[0], o):
                poly.append(list(reversed(h)))
                break
    if not polys:
        return None
    return {"type": "Polygon", "coordinates": polys[0]} if len(polys) == 1 else \
           {"type": "MultiPolygon", "coordinates": polys}


def parse_map(items) -> dict:
    out = {}
    for item in items:
        value, _, tags = item.partition("=")
        if not tags:
            raise ValueError(f"--map needs VALUE=key:val[,key:val]: {item}")
        t = {}
        for pair in tags.split(","):
            k, _, v = pair.partition(":")
            if not k or not v:
                raise ValueError(f"bad tag in --map {item}: {pair}")
            t[k.strip()] = v.strip()
        out[value.strip()] = t
    return out


def convert(data: dict, field: str, mapping: dict, source: str) -> dict:
    if not source.strip():
        raise ValueError("--source (who made the data and its licence) is required")
    feats = []
    if data.get("type") == "FeatureCollection":
        items = [(f.get("properties") or {}, f.get("geometry")) for f in data.get("features", [])]
    else:
        items = [(f.get("attributes") or {}, esri_rings_to_geometry((f.get("geometry") or {}).get("rings", [])))
                 for f in data.get("features", [])]
    for props, geom in items:
        if not geom or geom.get("type") not in ("Polygon", "MultiPolygon"):
            continue
        tags = mapping.get(str(props.get(field)))
        if tags is None:
            continue
        p = dict(tags)
        p["source"] = source
        feats.append({"type": "Feature", "properties": p, "geometry": geom})
    return {"type": "FeatureCollection", "source": source, "features": feats}


def fetch(url: str, bbox: str, page: int = 1000, opener=urllib.request.urlopen) -> dict:
    w, s, e, n = (float(v) for v in bbox.split(","))
    feats, offset = [], 0
    while True:
        q = urllib.parse.urlencode({
            "where": "1=1", "geometry": f"{w},{s},{e},{n}", "geometryType": "esriGeometryEnvelope",
            "inSR": "4326", "outSR": "4326", "spatialRel": "esriSpatialRelIntersects", "outFields": "*",
            "returnGeometry": "true", "f": "geojson", "resultOffset": offset, "resultRecordCount": page})
        with opener(url.rstrip("/") + "/query?" + q, timeout=60) as r:
            d = json.loads(r.read().decode("utf-8"))
        if "error" in d:
            raise RuntimeError(f"ArcGIS error: {d['error']}")
        got = d.get("features", [])
        feats += got
        more = d.get("exceededTransferLimit") or (d.get("properties") or {}).get("exceededTransferLimit")
        if not got or not more:
            break
        offset += len(got)
    return {"type": "FeatureCollection", "features": feats}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("input", nargs="?")
    ap.add_argument("--url")
    ap.add_argument("--bbox")
    ap.add_argument("--field", required=True)
    ap.add_argument("--map", action="append", default=[], required=True)
    ap.add_argument("--source", required=True)
    ap.add_argument("-o", "--output", required=True)
    a = ap.parse_args(argv)
    if bool(a.input) == bool(a.url):
        ap.error("give INPUT.json or --url (with --bbox)")
    data = fetch(a.url, a.bbox) if a.url else json.loads(Path(a.input).read_text(encoding="utf-8"))
    out = convert(data, a.field, parse_map(a.map), a.source)
    Path(a.output).write_text(json.dumps(out) + "\n", encoding="utf-8")
    print(f"{len(out['features'])} features with OSM tags written to {a.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
