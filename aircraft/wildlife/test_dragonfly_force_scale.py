#!/usr/bin/env python3
"""Tests for explicit dimensional scaling of published dragonfly CFD coefficients."""
from pathlib import Path
import unittest

from dragonfly_force_scale import (
    DragonflyCFDForceScale,
    dimensionalize_cfd_point,
)
from dragonfly_cfd_lookup import DragonflyForwardFlightCfdTable

REGISTRY = Path(__file__).with_name("species-profiles.json")


class DragonflyForceScaleTests(unittest.TestCase):
    def test_paper_reference_area_and_velocity_are_loaded_from_model_basis(self):
        estimate = DragonflyForwardFlightCfdTable.from_registry(REGISTRY).estimate(
            advance_ratio=0.15, hindwing_phase_difference_deg=180
        )
        scale = DragonflyCFDForceScale(
            registry_path=REGISTRY,
            air_density_kg_m3=1.2,
        )
        result = scale.dimensionalize(estimate)
        self.assertAlmostEqual(result.reference_velocity_u_mps, 2.5)
        self.assertAlmostEqual(result.reference_area_s_f_plus_s_h_m2, 0.000907)
        self.assertAlmostEqual(result.dynamic_pressure_pa, 3.75)
        self.assertAlmostEqual(result.force_scale_n_per_coefficient, 0.00340125)
        self.assertIn("one forewing plus one hindwing", result.reference_area_source)
        self.assertEqual(result.symmetry_factor_applied, 1.0)
        self.assertIn("computes only the right side of the plane of symmetry", result.symmetry_note)

    def test_per_wing_and_total_forces_use_published_coefficient_basis(self):
        result = dimensionalize_cfd_point(
            REGISTRY,
            air_density_kg_m3=1.2,
            advance_ratio=0.15,
            hindwing_phase_difference_deg=180,
        )
        scale = 0.00340125
        self.assertAlmostEqual(result.forewing_vertical_force_n, 0.68 * scale)
        self.assertAlmostEqual(result.hindwing_vertical_force_n, 0.70 * scale)
        self.assertAlmostEqual(result.total_vertical_force_n, 1.38 * scale)
        self.assertAlmostEqual(result.forewing_thrust_force_n, 0.063 * scale)
        self.assertAlmostEqual(result.hindwing_thrust_force_n, -0.059 * scale)
        self.assertAlmostEqual(result.total_thrust_force_n, 0.004 * scale)
        self.assertAlmostEqual(result.body_drag_proxy_force_n, 0.004 * scale)
        self.assertAlmostEqual(result.target_weight_support_force_n, 1.35 * scale)
        self.assertAlmostEqual(result.vertical_balance_residual_n, 0.03 * scale)
        self.assertAlmostEqual(result.body_drag_balance_residual_n, 0.0)

    def test_air_density_is_explicit_and_force_scale_is_linear_in_density(self):
        point = dict(
            registry_path=REGISTRY,
            advance_ratio=0.3,
            hindwing_phase_difference_deg=90,
        )
        low = dimensionalize_cfd_point(air_density_kg_m3=1.0, **point)
        high = dimensionalize_cfd_point(air_density_kg_m3=2.0, **point)
        self.assertAlmostEqual(high.force_scale_n_per_coefficient,
                               2.0 * low.force_scale_n_per_coefficient)
        self.assertEqual(low.reference_area_s_f_plus_s_h_m2,
                         high.reference_area_s_f_plus_s_h_m2)

    def test_reference_area_override_requires_source_label(self):
        estimate = DragonflyForwardFlightCfdTable.from_registry(REGISTRY).estimate(
            advance_ratio=0.0, hindwing_phase_difference_deg=180
        )
        with self.assertRaises(ValueError):
            DragonflyCFDForceScale(
                registry_path=REGISTRY,
                air_density_kg_m3=1.2,
                reference_area_s_f_plus_s_h_m2=0.0012,
            )
        scaler = DragonflyCFDForceScale(
            registry_path=REGISTRY,
            air_density_kg_m3=1.2,
            reference_area_s_f_plus_s_h_m2=0.0012,
            reference_area_source="caller-provided measured planform area",
        )
        result = scaler.dimensionalize(estimate)
        self.assertEqual(result.reference_area_s_f_plus_s_h_m2, 0.0012)
        self.assertEqual(result.reference_area_source,
                         "caller-provided measured planform area")

    def test_bad_density_and_area_are_rejected(self):
        for density in (0, -1, float("nan"), float("inf"), True):
            with self.subTest(density=density):
                with self.assertRaises(ValueError):
                    DragonflyCFDForceScale(
                        registry_path=REGISTRY, air_density_kg_m3=density
                    )
        with self.assertRaises(ValueError):
            DragonflyCFDForceScale(
                registry_path=REGISTRY,
                air_density_kg_m3=1.2,
                reference_area_s_f_plus_s_h_m2=0.0,
                reference_area_source="bad",
            )

    def test_drag_proxy_source_and_symmetry_caveat_are_preserved(self):
        result = dimensionalize_cfd_point(
            REGISTRY,
            air_density_kg_m3=1.2,
            advance_ratio=0.6,
            hindwing_phase_difference_deg=0,
        )
        self.assertEqual(result.body_drag_source_species, "Sympetrum sanguineum")
        self.assertIn("central mirroring", result.symmetry_note)
        self.assertEqual(result.symmetry_factor_applied, 1.0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
