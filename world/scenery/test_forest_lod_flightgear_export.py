import json
from pathlib import Path
import tempfile
import unittest

from forest_lod import ForestPatch, TileBounds
from forest_lod_flightgear_export import (
    export_flightgear_forest_tile,
    write_flightgear_forest_tile,
    write_osm_forest_geojson_tile,
)

DATUM = "NAVD88"
FRAME = "NAD83(2011)-epoch-2010.00"
TILE = TileBounds(0.0, 0.0, 1024.0, 1024.0)
ORIGIN_XY = (512.0, 512.0)
ORIGIN_LON_LAT = (-81.0, 31.0)


def square(x0, y0, x1, y1):
    return ((x0, y0), (x1, y0), (x1, y1), (x0, y1))


def make_patch(patch_id="forest-test", *, holes=(), density=1.0, ground=100.0):
    return ForestPatch(
        patch_id=patch_id,
        crs="EPSG:32617",
        exterior=square(0.0, 0.0, 1024.0, 1024.0),
        holes=holes,
        canopy_height_m=20.0,
        canopy_density=density,
        landcover_source="OSM:landuse=forest",
        canopy_height_source="LiDAR:canopy-height",
        canopy_density_source="LiDAR:canopy-cover",
        ground_elevation_m=ground,
        vertical_datum=DATUM,
        vertical_reference_frame=FRAME,
    )


def export(patch, **kwargs):
    return export_flightgear_forest_tile(
        patch,
        TILE,
        tile_origin_xy=ORIGIN_XY,
        tile_origin_lon_lat=ORIGIN_LON_LAT,
        terrain_vertical_datum=DATUM,
        terrain_reference_frame=FRAME,
        samples_per_axis=4,
        **kwargs,
    )


def face_count(ac_text):
    return int(next(line.split()[1] for line in ac_text.splitlines() if line.startswith("numsurf ")))


class FlightGearForestExportTests(unittest.TestCase):
    def test_exports_full_area_far_and_regional_meshes(self):
        files = export(make_patch())
        fragment = next(value for name, value in files.items() if name.endswith(".stg.fragment"))
        self.assertIn("OBJECT_STATIC", fragment)
        self.assertIn("0.0 0.0 0.0", fragment)
        far_name = next(name for name in files if name.endswith("_far.ac"))
        regional_name = next(name for name in files if name.endswith("_regional.ac"))
        self.assertGreater(face_count(files[far_name]), 0)
        self.assertGreater(face_count(files[regional_name]), 0)
        self.assertTrue(files[far_name].startswith("AC3Db\n"))
        self.assertIn('texture "', files[far_name])

    def test_far_mesh_is_range_gated_and_uses_absolute_ground_height(self):
        files = export(make_patch())
        far_xml = next(value for name, value in files.items() if name.endswith("_far.xml"))
        self.assertIn("<min-m>25000.0</min-m>", far_xml)
        self.assertIn("<max-m>200000.0</max-m>", far_xml)
        far_ac = next(value for name, value in files.items() if name.endswith("_far.ac"))
        lines = far_ac.splitlines()
        vertex_line = lines[lines.index(next(x for x in lines if x.startswith("numvert "))) + 1]
        x, y, z = map(float, vertex_line.split())
        self.assertAlmostEqual(x, 512.0, places=3)
        self.assertAlmostEqual(y, 120.0, places=3)
        self.assertAlmostEqual(z, 512.0, places=3)

    def test_mesh_drapes_to_supplied_terrain_sampler(self):
        files = export(
            make_patch(),
            ground_height_sampler=lambda x, y: 90.0 + 0.01 * x + 0.02 * y,
        )
        far_ac = next(value for name, value in files.items() if name.endswith("_far.ac"))
        lines = far_ac.splitlines()
        start = lines.index(next(x for x in lines if x.startswith("numvert "))) + 1
        first_vertex = list(map(float, lines[start].split()))
        expected_ground = 90.0 + 0.01 * 0.0 + 0.02 * 0.0
        self.assertAlmostEqual(first_vertex[1], expected_ground + 20.0, places=3)

    def test_holes_remove_interior_mesh_faces(self):
        solid = export(make_patch("solid"))
        perforated = export(make_patch("with-hole", holes=(square(384, 384, 640, 640),)))
        solid_ac = next(value for name, value in solid.items() if name.endswith("_far.ac"))
        hole_ac = next(value for name, value in perforated.items() if name.endswith("_far.ac"))
        self.assertGreater(face_count(solid_ac), face_count(hole_ac))

    def test_texture_names_do_not_collide_between_patches(self):
        first = export(make_patch("forest-one"))
        second = export(make_patch("forest-two"))
        first_texture = next(name for name in first if name.endswith(".png"))
        second_texture = next(name for name in second if name.endswith(".png"))
        self.assertNotEqual(first_texture, second_texture)
        self.assertTrue(first[first_texture].startswith(b"\x89PNG\r\n\x1a\n"))
        first_ac = next(value for name, value in first.items() if name.endswith("_far.ac"))
        self.assertIn(first_texture, first_ac)

    def test_provenance_and_face_counts_are_written(self):
        files = export(make_patch())
        metadata = json.loads(next(value for name, value in files.items() if name.endswith(".forest.json")))
        self.assertEqual(metadata["terrain_vertical_datum"], DATUM)
        self.assertEqual(metadata["terrain_reference_frame"], FRAME)
        self.assertEqual(metadata["canopy_height_source"], "LiDAR:canopy-height")
        self.assertEqual(metadata["coverage_mode"], "full-area-interior-mesh")
        self.assertGreater(metadata["faces_per_lod"]["far"], 0)

    def test_datum_mismatch_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "vertical datums differ"):
            export_flightgear_forest_tile(
                make_patch(),
                TILE,
                tile_origin_xy=ORIGIN_XY,
                tile_origin_lon_lat=ORIGIN_LON_LAT,
                terrain_vertical_datum="EGM2008",
                terrain_reference_frame=FRAME,
            )

    def test_unreferenced_constant_ground_height_is_rejected(self):
        patch = ForestPatch(
            patch_id="no-datum",
            crs="EPSG:32617",
            exterior=square(0, 0, 1024, 1024),
        )
        with self.assertRaisesRegex(ValueError, "ground-height sampler"):
            export(patch)

    def test_invalid_sampler_height_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "ground elevation must be finite"):
            export(make_patch(), ground_height_sampler=lambda _x, _y: float("nan"))

    def test_large_tiles_must_be_subdivided(self):
        huge = TileBounds(0.0, 0.0, 25000.0, 25000.0)
        with self.assertRaisesRegex(ValueError, "exceeds 8 km"):
            export_flightgear_forest_tile(
                make_patch(),
                huge,
                tile_origin_xy=(12500.0, 12500.0),
                tile_origin_lon_lat=ORIGIN_LON_LAT,
                terrain_vertical_datum=DATUM,
                terrain_reference_frame=FRAME,
            )


    def test_osm_geojson_writes_full_area_flightgear_forest_assets(self):
        geojson = {
            "type": "FeatureCollection",
            "features": [{
                "type": "Feature",
                "id": "osm-forest-42",
                "properties": {
                    "landuse": "forest",
                    "canopy_height": "22m",
                    "canopy_cover": "90%",
                    "leaf_type": "broadleaved",
                    "leaf_cycle": "deciduous",
                },
                "geometry": {
                    "type": "Polygon",
                    "coordinates": [[
                        [-81.0, 31.0],
                        [-80.99, 31.0],
                        [-80.99, 31.01],
                        [-81.0, 31.01],
                        [-81.0, 31.0],
                    ]],
                },
            }],
        }
        project = lambda lon, lat: ((lon + 81.0) * 100000.0, (lat - 31.0) * 100000.0)
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp)
            stg = directory / "654321.stg"
            files = write_osm_forest_geojson_tile(
                directory,
                stg.name,
                geojson,
                TileBounds(0.0, 0.0, 1024.0, 1024.0),
                target_crs="EPSG:32617",
                project_xy=project,
                tile_origin_xy=(512.0, 512.0),
                tile_origin_lon_lat=(-80.995, 31.005),
                terrain_vertical_datum=DATUM,
                terrain_reference_frame=FRAME,
                ground_height_sampler=lambda _x, _y: 100.0,
                samples_per_axis=4,
            )
            self.assertTrue(any(name.endswith("_far.ac") for name in files))
            self.assertTrue(any(name.endswith("_regional.ac") for name in files))
            metadata = json.loads(next(
                value for name, value in files.items() if name.endswith(".forest.json")
            ))
            self.assertEqual(metadata["landcover_source"], "OSM:landuse=forest")
            self.assertEqual(metadata["canopy_height_source"], "OSM-tag:canopy_height")
            self.assertEqual(metadata["canopy_density_source"], "OSM-tag:canopy_cover")
            self.assertEqual(
                sum(line.startswith("OBJECT_STATIC") for line in stg.read_text().splitlines()),
                2,
            )

    def test_stg_entries_are_appended_once(self):
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp)
            stg = directory / "123456.stg"
            stg.write_text("OBJECT_BASE 123456.btg\n", encoding="utf-8")
            first = write_flightgear_forest_tile(
                directory, stg.name, make_patch(), TILE,
                tile_origin_xy=ORIGIN_XY,
                tile_origin_lon_lat=ORIGIN_LON_LAT,
                terrain_vertical_datum=DATUM,
                terrain_reference_frame=FRAME,
                samples_per_axis=4,
            )
            second = write_flightgear_forest_tile(
                directory, stg.name, make_patch(), TILE,
                tile_origin_xy=ORIGIN_XY,
                tile_origin_lon_lat=ORIGIN_LON_LAT,
                terrain_vertical_datum=DATUM,
                terrain_reference_frame=FRAME,
                samples_per_axis=4,
            )
            self.assertTrue(first)
            self.assertTrue(second)
            lines = stg.read_text(encoding="utf-8").splitlines()
            self.assertEqual(sum(line.startswith("OBJECT_STATIC") for line in lines), 2)
            self.assertTrue(any(path.suffix == ".png" for path in directory.iterdir()))
            self.assertTrue(any(path.suffix == ".ac" for path in directory.iterdir()))


if __name__ == "__main__":
    unittest.main(verbosity=2)
