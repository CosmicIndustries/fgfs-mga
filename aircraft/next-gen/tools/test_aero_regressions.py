#!/usr/bin/env python3
"""Regression tests for next-gen aerodynamic coefficient table generation.

Run from this directory:
    python3 -m unittest discover -s tests -p 'test_*.py' -v

These tests intentionally describe physical/numerical invariants. On the current
implementation, the stall-breakpoint and CL0-offset tests are expected to expose
known defects; they should turn green only after the generator is corrected.
"""
import math
import os
import sys
import unittest

TOOLS_DIR = os.path.dirname(os.path.abspath(__file__))
if TOOLS_DIR not in sys.path:
    sys.path.insert(0, TOOLS_DIR)

import fdmgen


class LiftTableRegressionTests(unittest.TestCase):
    def setUp(self):
        self.base = {
            "CLa": 5.5,
            "alpha_stall": 12.0,
            "CLmax": 1.4,
            "CL0": 0.0,
        }

    @staticmethod
    def alpha_map(rows):
        return {round(math.degrees(alpha), 6): cl for alpha, cl in rows}

    def test_actual_stall_angle_is_an_explicit_table_knot(self):
        """The lookup table must represent the configured stall breakpoint."""
        rows, _ = fdmgen.cl_tables(dict(self.base))
        angles = self.alpha_map(rows)
        self.assertIn(
            12.0,
            angles,
            "alpha_stall=12 deg is missing; interpolation smears the stall break",
        )

    def test_lift_curve_reaches_clmax_at_stall_breakpoint(self):
        """CL at the configured positive stall angle must equal declared CLmax."""
        rows, _ = fdmgen.cl_tables(dict(self.base))
        angles = self.alpha_map(rows)
        self.assertIn(12.0, angles, "configured stall angle is not tabulated")
        self.assertAlmostEqual(angles[12.0], self.base["CLmax"], places=6)

    def test_zero_lift_offset_is_not_dropped_above_twenty_degrees(self):
        """CL0 is a baseline offset, not a correction that vanishes at 20 deg."""
        no_offset = dict(self.base, CL0=0.0)
        with_offset = dict(self.base, CL0=0.1)
        rows0, _ = fdmgen.cl_tables(no_offset)
        rows1, _ = fdmgen.cl_tables(with_offset)
        cl0 = self.alpha_map(rows0)
        cl1 = self.alpha_map(rows1)
        for angle in (-30.0, 25.0, 30.0):
            with self.subTest(angle=angle):
                self.assertAlmostEqual(
                    cl1[angle] - cl0[angle],
                    0.1,
                    places=6,
                    msg=f"CL0 offset disappears or changes at alpha={angle} deg",
                )

    def test_generated_lift_and_mach_tables_are_finite(self):
        """No NaN or infinity may enter JSBSim lookup tables."""
        rows, mach_rows = fdmgen.cl_tables(dict(self.base))
        for alpha, cl in rows:
            self.assertTrue(math.isfinite(alpha))
            self.assertTrue(math.isfinite(cl))
        for mach, factor in mach_rows:
            self.assertTrue(math.isfinite(mach))
            self.assertTrue(math.isfinite(factor))
            self.assertGreater(factor, 0.0)


if __name__ == "__main__":
    unittest.main()
