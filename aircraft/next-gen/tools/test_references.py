"""Regression tests for the published-figure verdict rules in references.py (standard library only)."""
import math
import unittest

import references as r


class BandTests(unittest.TestCase):
    def test_band_uses_published_rounding_when_wider_than_two_percent(self):
        self.assertEqual(r.band(r.HYPERSONIC["sr72"]), (5.5, 6.5))
        lo, hi = r.band(r.CRUISE_SPEED["x59"])
        self.assertAlmostEqual(lo, 1.35); self.assertAlmostEqual(hi, 1.45)

    def test_band_uses_two_percent_when_rounding_is_finer(self):
        lo, hi = r.band(r.TOP_SPEED["fury"])
        self.assertAlmostEqual(lo, 0.95 * 0.98); self.assertAlmostEqual(hi, 0.95 * 1.02)

    def test_minimum_is_one_sided(self):
        self.assertEqual(r.band(r.TOP_SPEED["f47"]), (2.0, math.inf))


class SpeedVerdictTests(unittest.TestCase):
    def test_unpublished_is_blocked_even_when_close_to_model_target(self):
        status, text = r.speed_verdict(None, 0.851, 0.85)
        self.assertEqual(status, r.BLOCKED)
        self.assertIn("UNCHARACTERIZED", text)

    def test_overshoot_of_published_maximum_fails(self):
        status, text = r.speed_verdict(r.HYPERSONIC["sr72"], 6.92)
        self.assertEqual(status, r.FAIL)
        self.assertIn("above the band", text)

    def test_undershoot_fails(self):
        self.assertEqual(r.speed_verdict(r.TOP_SPEED["fury"], 0.90)[0], r.FAIL)

    def test_inside_band_passes(self):
        self.assertEqual(r.speed_verdict(r.TOP_SPEED["fury"], 0.937)[0], r.PASS)

    def test_minimum_passes_and_says_upper_is_uncharacterized(self):
        status, text = r.speed_verdict(r.TOP_SPEED["f47"], 2.32)
        self.assertEqual(status, r.PASS)
        self.assertIn("UNCHARACTERIZED", text)
        self.assertEqual(r.speed_verdict(r.TOP_SPEED["f47"], 1.95)[0], r.FAIL)

    def test_no_steady_window_against_published_figure_fails(self):
        self.assertEqual(r.speed_verdict(r.CRUISE_SPEED["x59"], None)[0], r.FAIL)

    def test_no_steady_window_without_figure_is_blocked(self):
        self.assertEqual(r.speed_verdict(None, None)[0], r.BLOCKED)


class TakeoffVerdictTests(unittest.TestCase):
    def test_no_published_takeoff_figures_is_blocked(self):
        for name, ref in r.TAKEOFF.items():
            with self.subTest(aircraft=name):
                self.assertEqual(r.takeoff_performance_verdict(ref, 180.0, 3000.0, 150.0)[0], r.BLOCKED)

    def test_liftoff_below_published_stall_fails(self):
        self.assertEqual(r.takeoff_performance_verdict(r.TAKEOFF["x57"], 55.0, 1500.0, 58.0)[0], r.FAIL)

    def test_published_band_and_roll_decide(self):
        ref = {"stall_kt": None, "liftoff_band_kt": (140.0, 150.0), "ground_roll_max_ft": 3000.0, "source": "test"}
        self.assertEqual(r.takeoff_performance_verdict(ref, 145.0, 2900.0, 140.0)[0], r.PASS)
        self.assertEqual(r.takeoff_performance_verdict(ref, 160.0, 2900.0, 140.0)[0], r.FAIL)
        self.assertEqual(r.takeoff_performance_verdict(ref, 145.0, 3100.0, 140.0)[0], r.FAIL)


class SourceDisciplineTests(unittest.TestCase):
    def test_every_published_figure_has_source_url_and_wording(self):
        for table in (r.TOP_SPEED, r.HYPERSONIC, r.CRUISE_SPEED):
            for name, ref in table.items():
                if ref is None:
                    continue
                with self.subTest(aircraft=name):
                    self.assertTrue(ref["source"] and ref["wording"] and ref["read"])
                    self.assertTrue(ref["url"].startswith("https://"))
                    self.assertIn(ref["kind"], ("min", "max"))

    def test_all_eleven_jets_are_listed(self):
        jets = {"b21", "rq180", "f47", "sr72", "fury", "yfq42", "faxx", "x59", "vectis", "x57", "x66"}
        self.assertEqual(set(r.TOP_SPEED), jets)
        self.assertEqual(set(r.TAKEOFF), jets)


if __name__ == "__main__":
    unittest.main(verbosity=2)
