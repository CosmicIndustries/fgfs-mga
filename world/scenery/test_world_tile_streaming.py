import unittest

from world_tile_streaming import (
    AOI_LAYERS,
    BASE_LAYERS,
    GeoBounds,
    Observer,
    View,
    plan_world_tiles,
)


class WorldTileStreamingTests(unittest.TestCase):
    def test_100000_ft_uses_the_geometric_horizon_not_a_fixed_90km_cap(self):
        observer = Observer(31.0, -82.0, 100_000 * 0.3048)
        plan = plan_world_tiles(observer, View(horizontal_fov_deg=360), level=5)
        self.assertAlmostEqual(plan.geometric_horizon_slant_m / 1000, 623.9, delta=0.3)
        self.assertGreater(plan.horizon_central_angle_deg, 5.0)
        self.assertGreater(plan.selected_tile_count, 5)
        self.assertTrue(all(r.layers == BASE_LAYERS for r in plan.requests))

    def test_atmospheric_visibility_and_streamed_range_bound_geometry(self):
        observer = Observer(0, 0, 100_000 * 0.3048)
        plan = plan_world_tiles(
            observer, View(horizontal_fov_deg=360), level=6,
            atmospheric_visibility_m=80_000,
            streamed_world_range_m=120_000,
        )
        self.assertEqual(plan.usable_slant_range_m, 80_000)
        self.assertLess(plan.horizon_central_angle_deg, 1.0)

    def test_view_heading_reduces_requests_to_forward_sector(self):
        observer = Observer(0, 0, 100_000 * 0.3048)
        forward = plan_world_tiles(
            observer, View(heading_deg=0, horizontal_fov_deg=90), level=6
        )
        reverse = plan_world_tiles(
            observer, View(heading_deg=180, horizontal_fov_deg=90), level=6
        )
        self.assertGreater(forward.selected_tile_count, 0)
        forward_keys = {r.key for r in forward.requests}
        reverse_keys = {r.key for r in reverse.requests}
        self.assertNotEqual(forward_keys, reverse_keys)

    def test_antimeridian_tiles_are_enumerated_on_both_sides(self):
        observer = Observer(0.0, 179.5, 100_000 * 0.3048)
        plan = plan_world_tiles(observer, View(horizontal_fov_deg=360), level=6)
        longitudes = [r.center_longitude_deg for r in plan.requests]
        self.assertTrue(any(lon > 170 for lon in longitudes))
        self.assertTrue(any(lon < -170 for lon in longitudes))

    def test_high_resolution_aoi_adds_semantic_layers_only_to_intersecting_tiles(self):
        observer = Observer(31.0, -82.0, 100_000 * 0.3048)
        aoi = GeoBounds(30.5, 31.5, -82.5, -81.5, "airport-corridor")
        plan = plan_world_tiles(
            observer, View(horizontal_fov_deg=360), level=6,
            high_resolution_areas=(aoi,),
        )
        high_res = [r for r in plan.requests if r.request_class == "high-resolution-aoi"]
        global_only = [r for r in plan.requests if r.request_class == "global-coarse"]
        self.assertTrue(high_res)
        self.assertTrue(global_only)
        self.assertTrue(all(set(AOI_LAYERS).issubset(r.layers) for r in high_res))
        self.assertTrue(all(not set(AOI_LAYERS).intersection(r.layers) for r in global_only))
        self.assertTrue(all("airport-corridor" in r.aoi_names for r in high_res))

    def test_request_budget_truncates_deterministically(self):
        observer = Observer(31.0, -82.0, 100_000 * 0.3048)
        first = plan_world_tiles(
            observer, View(horizontal_fov_deg=360), level=8, max_requests=25
        )
        second = plan_world_tiles(
            observer, View(horizontal_fov_deg=360), level=8, max_requests=25
        )
        self.assertTrue(first.budget_truncated)
        self.assertEqual(first.selected_tile_count, 25)
        self.assertEqual(
            [r.key for r in first.requests],
            [r.key for r in second.requests],
        )

    def test_rejects_invalid_observer_view_and_tile_levels(self):
        with self.assertRaises(ValueError):
            Observer(91, 0, 100)
        with self.assertRaises(ValueError):
            View(horizontal_fov_deg=361)
        with self.assertRaises(ValueError):
            plan_world_tiles(Observer(0, 0, 100), View(), level=13)


if __name__ == "__main__":
    unittest.main(verbosity=2)
