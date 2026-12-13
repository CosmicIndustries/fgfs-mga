#!/usr/bin/env python3
"""Tests for bounded interpolation of published dragonfly CFD balance data."""
from pathlib import Path
import copy
import json
import unittest

from dragonfly_cfd_lookup import DragonflyForwardFlightCfdTable

REGISTRY = Path(__file__).with_name("species-profiles.json")


class DragonflyCfdLookupTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.table = DragonflyForwardFlightCfdTable.from_registry(REGISTRY)

    def test_exact_published_case_reproduces_table_row(self):
        result = self.table.estimate(
            hindwing_phase_difference_deg=180,
            advance_ratio=0.15,
        )
        self.assertEqual(result.downstroke_angle_of_attack_deg, 44.0)
        self.assertEqual(result.upstroke_angle_of_attack_deg, 14.0)
        self.assertEqual(result.mean_vertical_force_coefficient_forewing, 0.68)
        self.assertEqual(result.mean_vertical_force_coefficient_hindwing, 0.70)
        self.assertEqual(result.mean_thrust_coefficient_forewing, 0.063)
        self.assertEqual(result.mean_thrust_coefficient_hindwing, -0.059)
        self.assertEqual(result.mean_vertical_force_coefficient, 1.38)
        self.assertEqual(result.mean_thrust_coefficient, 0.004)
        self.assertEqual(result.modeled_forward_flow_speed_mps, 0.62)
        self.assertEqual(result.interpolation_fraction, 0.0)

    def test_interpolates_only_within_the_same_hindwing_phase_case(self):
        result = self.table.estimate(
            hindwing_phase_difference_deg=180,
            advance_ratio=0.225,
        )
        self.assertAlmostEqual(result.downstroke_angle_of_attack_deg, 40.0)
        self.assertAlmostEqual(result.upstroke_angle_of_attack_deg, 18.0)
        self.assertAlmostEqual(result.mean_vertical_force_coefficient_forewing, 0.67)
        self.assertAlmostEqual(result.mean_vertical_force_coefficient_hindwing, 0.695)
        self.assertAlmostEqual(result.mean_thrust_coefficient_forewing, 0.0645)
        self.assertAlmostEqual(result.mean_thrust_coefficient_hindwing, -0.054)
        self.assertAlmostEqual(result.mean_vertical_force_coefficient, 1.365)
        self.assertAlmostEqual(result.mean_thrust_coefficient, 0.0105)
        self.assertAlmostEqual(result.modeled_forward_flow_speed_mps, 0.925)
        self.assertEqual(result.hindwing_phase_difference_deg, 180.0)

    def test_preserves_cross_species_body_drag_proxy_label(self):
        result = self.table.estimate(
            hindwing_phase_difference_deg=90,
            advance_ratio=0.30,
        )
        self.assertEqual(result.body_drag_coefficient_source_species, "Sympetrum sanguineum")
        self.assertAlmostEqual(result.body_drag_coefficient_proxy, 0.020)
        self.assertEqual(result.data_class, "published_computational_model_interpolation")
        self.assertEqual(result.provenance_doi, "10.1242/jeb.01852")

    def test_accepts_endpoints_but_refuses_extrapolation(self):
        lower = self.table.estimate(
            hindwing_phase_difference_deg=0, advance_ratio=0.0
        )
        upper = self.table.estimate(
            hindwing_phase_difference_deg=0, advance_ratio=0.75
        )
        self.assertEqual(lower.modeled_forward_flow_speed_mps, 0.0)
        self.assertEqual(upper.modeled_forward_flow_speed_mps, 3.08)
        with self.assertRaisesRegex(ValueError, "extrapolation is disabled"):
            self.table.estimate(hindwing_phase_difference_deg=180, advance_ratio=0.8)
        with self.assertRaisesRegex(ValueError, "extrapolation is disabled"):
            self.table.estimate(hindwing_phase_difference_deg=180, advance_ratio=-0.01)

    def test_only_published_phase_cases_are_accepted(self):
        with self.assertRaisesRegex(ValueError, "published CFD case"):
            self.table.estimate(hindwing_phase_difference_deg=120, advance_ratio=0.3)

    def test_invalid_values_are_rejected(self):
        for value in (float("nan"), float("inf"), True):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    self.table.estimate(
                        hindwing_phase_difference_deg=180,
                        advance_ratio=value,
                    )

    def test_loader_rejects_missing_forewing_or_hindwing_coefficient(self):
        registry = json.loads(REGISTRY.read_text(encoding="utf-8"))
        species = next(x for x in registry["species"] if x["species_id"] == "aeshna_juncea")
        dataset = next(
            x for x in species["datasets"]
            if x["dataset_id"] == "wang_sun_2005_forward_flight_cfd_cases"
        )
        broken = copy.deepcopy(dataset)
        del broken["balance_solution_samples"][0]["mean_thrust_coefficient_hindwing"]
        with self.assertRaisesRegex(ValueError, "missing finite field"):
            DragonflyForwardFlightCfdTable(species, broken)

    def test_loader_rejects_mislabeled_cross_species_drag_proxy(self):
        registry = json.loads(REGISTRY.read_text(encoding="utf-8"))
        species = next(x for x in registry["species"] if x["species_id"] == "aeshna_juncea")
        dataset = next(
            x for x in species["datasets"]
            if x["dataset_id"] == "wang_sun_2005_forward_flight_cfd_cases"
        )
        broken = copy.deepcopy(dataset)
        broken["body_drag_coefficient_table_source"]["source_species"] = "aeshna_juncea"
        with self.assertRaisesRegex(ValueError, "cross-species drag proxy"):
            DragonflyForwardFlightCfdTable(species, broken)

    def test_unknown_species_is_not_silently_treated_as_this_model(self):
        with self.assertRaises(KeyError):
            DragonflyForwardFlightCfdTable.from_registry(
                REGISTRY, species_id="aeshna_cyanea"
            )


if __name__ == "__main__":
    unittest.main(verbosity=2)
