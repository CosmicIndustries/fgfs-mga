import io
import json
import math
import tempfile
import unittest
from pathlib import Path

import arcgis_to_osm as a2o
from fg_terrain_grid import FG_TERRAIN_DATUM, TerrainGrid
from fg_tiles import LocalProjection, bucket_at, buckets_in
from fgfs_mga_forest import export

KEZM = (-83.1287, 32.2164)


def write_grid(path, west, south, east, north, step, fn):
    lines = ["lat,lon,elev_m"]
    ni, nj = round((north - south) / step), round((east - west) / step)
    for i in range(ni + 1):
        for j in range(nj + 1):
            lat, lon = south + (north - south) * i / ni, west + (east - west) * j / nj
            lines.append(f"{lat:.7f},{lon:.7f},{fn(lon, lat):.3f}")
    Path(path).write_text("\n".join(lines) + "\n")


def square(lon, lat, half_deg, hole=False):
    outer = [[lon - half_deg, lat - half_deg], [lon + half_deg, lat - half_deg],
             [lon + half_deg, lat + half_deg], [lon - half_deg, lat + half_deg], [lon - half_deg, lat - half_deg]]
    rings = [outer]
    if hole:
        h = half_deg / 3
        rings.append([[lon - h, lat - h], [lon - h, lat + h], [lon + h, lat + h], [lon + h, lat - h], [lon - h, lat - h]])
    return rings


class Tiles(unittest.TestCase):
    def test_known_flightgear_tiles(self):
        sfo = bucket_at(-122.375, 37.619)
        self.assertEqual(sfo.index, 942050)              # KSFO's tile in FlightGear's scenery
        self.assertEqual(sfo.base_path(), "w130n30/w123n37")
        kezm = bucket_at(*KEZM)
        self.assertEqual(kezm.base_path(), "w090n30/w084n32")
        self.assertEqual(kezm.index, (96 << 14) + (122 << 6) + (1 << 3) + 3)
        self.assertTrue(kezm.west <= KEZM[0] < kezm.east and kezm.south <= KEZM[1] < kezm.north)
        hnl = bucket_at(-157.92, 21.32)                   # below 22 deg: 1/8 degree wide
        self.assertAlmostEqual(hnl.east - hnl.west, 0.125)
        self.assertEqual(bucket_at(10.5, 50.1).base_path(), "e010n50/e010n50")

    def test_box_covers_every_bucket_once(self):
        bs = buckets_in(-83.4, 32.0, -82.9, 32.4)
        self.assertEqual(len({b.index for b in bs}), len(bs))
        self.assertEqual(len(bs), 3 * 4)   # -83.5..-82.75 in 0.25 deg columns, 32.0..32.5 in 1/8 deg rows

    def test_projection_round_trip(self):
        p = LocalProjection(*KEZM)
        x, y = p.forward(-83.0, 32.3)
        lon, lat = p.inverse(x, y)
        self.assertAlmostEqual(lon, -83.0, places=9)
        self.assertAlmostEqual(lat, 32.3, places=9)
        self.assertAlmostEqual(y, 0.0836 * 111195, delta=5)


class Terrain(unittest.TestCase):
    def test_bilinear_and_refusals(self):
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "g.csv"
            write_grid(f, -83.2, 32.1, -83.0, 32.3, 0.05, lambda lon, lat: 80 + 100 * (lat - 32.1))
            g = TerrainGrid.from_csv(f)
            self.assertAlmostEqual(g.height(-83.11, 32.2), 90.0, places=6)
            with self.assertRaises(ValueError):
                g.height(-83.3, 32.2)
            f.write_text(f.read_text().replace(",80.000\n", ",nan\n", 1))
            with self.assertRaises(ValueError):
                TerrainGrid.from_csv(f)


class ForestExport(unittest.TestCase):
    def test_kezm_forest_lands_in_its_tile_on_the_terrain(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            grid = d / "terrain.csv"
            write_grid(grid, -83.25, 32.13, -83.0, 32.25, 0.01, lambda lon, lat: 90 + 200 * (lat - 32.13))
            geo = {"type": "FeatureCollection", "features": [
                {"type": "Feature", "properties": {"landuse": "forest", "leaf_type": "needleleaved"},
                 "geometry": {"type": "Polygon", "coordinates": square(-83.06, 32.16, 0.02, hole=True)}},
                {"type": "Feature", "properties": {"building": "yes"},
                 "geometry": {"type": "Polygon", "coordinates": square(-83.1, 32.2, 0.001)}}]}
            info = export(geo, TerrainGrid.from_csv(grid), d / "scn", "test fixture, not real data")
            self.assertEqual(info["skipped_features"], 1)
            self.assertGreaterEqual(info["pieces"], 1)
            b = bucket_at(-83.06, 32.16)
            stg = d / "scn" / "Objects" / b.base_path() / f"{b.index}.stg"
            lines = stg.read_text().splitlines()
            self.assertTrue(lines and all(l.startswith("OBJECT_STATIC forest_") for l in lines))
            meta = json.loads(next(stg.parent.glob("*.forest.json")).read_text())
            self.assertEqual(meta["terrain_vertical_datum"], FG_TERRAIN_DATUM)
            self.assertEqual(meta["data_source"], "test fixture, not real data")
            # canopy vertices: the terrain under the forest is 92..100 m, the canopy default 18 m above it
            zs = []
            for ac in stg.parent.glob("*.ac"):
                lines_ac = ac.read_text().splitlines()
                k = next(i for i, l in enumerate(lines_ac) if l.startswith("numvert"))
                n = int(lines_ac[k].split()[1])
                zs += [float(l.split()[1]) for l in lines_ac[k + 1:k + 1 + n]]   # AC3D Y is FlightGear "up"
            self.assertTrue(zs)
            self.assertGreaterEqual(min(zs), 92.0 + 18.0 - 0.5)
            self.assertLessEqual(max(zs), 100.0 + 18.0 + 0.5)
            again = export(geo, TerrainGrid.from_csv(grid), d / "scn")
            self.assertEqual(stg.read_text().splitlines(), lines, "a second run must not duplicate STG lines")
            self.assertEqual(again["pieces"], info["pieces"])

    def test_forest_outside_terrain_is_refused(self):
        with tempfile.TemporaryDirectory() as d:
            grid = Path(d) / "t.csv"
            write_grid(grid, -83.25, 32.13, -83.2, 32.18, 0.01, lambda lon, lat: 90)
            geo = {"type": "FeatureCollection", "features": [
                {"type": "Feature", "properties": {"natural": "wood"},
                 "geometry": {"type": "Polygon", "coordinates": square(-82.0, 33.0, 0.01)}}]}
            with self.assertRaises(ValueError):
                export(geo, TerrainGrid.from_csv(grid), Path(d) / "scn")


class ArcgisToOsm(unittest.TestCase):
    def test_esri_rings_and_tags(self):
        outer_cw = [[0, 0], [0, 1], [1, 1], [1, 0], [0, 0]]          # clockwise: Esri outer ring
        hole_ccw = [[0.4, 0.4], [0.6, 0.4], [0.6, 0.6], [0.4, 0.6], [0.4, 0.4]]
        data = {"features": [
            {"attributes": {"CLASS": "Evergreen Forest"}, "geometry": {"rings": [outer_cw, hole_ccw]}},
            {"attributes": {"CLASS": "Open Water"}, "geometry": {"rings": [outer_cw]}}]}
        m = a2o.parse_map(["Evergreen Forest=landuse:forest,leaf_type:needleleaved"])
        out = a2o.convert(data, "CLASS", m, "County GIS, public domain")
        self.assertEqual(len(out["features"]), 1)
        f = out["features"][0]
        self.assertEqual(f["properties"], {"landuse": "forest", "leaf_type": "needleleaved",
                                           "source": "County GIS, public domain"})
        rings = f["geometry"]["coordinates"]
        self.assertEqual(len(rings), 2)
        self.assertGreater(a2o.ring_area2(rings[0]), 0)    # GeoJSON outer ring counter-clockwise
        self.assertLess(a2o.ring_area2(rings[1]), 0)
        with self.assertRaises(ValueError):
            a2o.convert(data, "CLASS", m, " ")

    def test_fetch_pages_until_done(self):
        pages = [{"features": [{"type": "Feature", "properties": {"C": 1}, "geometry": None}] * 2,
                  "exceededTransferLimit": True},
                 {"features": [{"type": "Feature", "properties": {"C": 2}, "geometry": None}]}]
        urls = []

        def opener(url, timeout):
            urls.append(url)
            return io.BytesIO(json.dumps(pages[len(urls) - 1]).encode())
        d = a2o.fetch("https://example.invalid/arcgis/rest/services/x/FeatureServer/0", "-83.3,32.1,-83.0,32.3",
                      page=2, opener=opener)
        self.assertEqual(len(d["features"]), 3)
        self.assertIn("resultOffset=2", urls[1])
        self.assertIn("outSR=4326", urls[0])


if __name__ == "__main__":
    unittest.main()
