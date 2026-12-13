#!/usr/bin/env python3
"""Analytical regression checks for the Skymaster UV-joint reaction model.

The tail's relative angular acceleration requires an equal-and-opposite
reaction moment on the airframe. These tests validate the generated sign and
the positive, joint-location-dependent inertia estimate; they do not replace
a live JSBSim/FlightGear dynamic test.
"""
import math
import os
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "src"))
import build_uvj


def tail_inertia_slug_ft2(joint_x_m):
    """Current analytic lumped-mass approximation copied from uvjoint.xml."""
    boom_term = 2.767 * (5.75 - joint_x_m) ** 3
    tail_term = 31.0 * (5.15 - joint_x_m) ** 2
    return 0.7376 * (boom_term + tail_term)


class UVJointDynamicsTests(unittest.TestCase):
    def test_pitch_reaction_opposes_tail_pitch_acceleration(self):
        body = build_uvj.AERO["PITCH"]
        self.assertIn(
            "<product><value>-1</value><property>uvjoint/inertia-slugft2</property>"
            "<property>uvjoint/pitch-accel-rps2</property></product>",
            body,
        )

    def test_yaw_reaction_opposes_tail_yaw_acceleration(self):
        body = build_uvj.AERO["YAW"]
        self.assertIn(
            "<product><value>-1</value><property>uvjoint/inertia-slugft2</property>"
            "<property>uvjoint/yaw-accel-rps2</property></product>",
            body,
        )


    def test_splitter_reports_surfaces_crossing_joint_plane(self):
        import contextlib
        import io
        with tempfile.TemporaryDirectory() as td:
            src = os.path.join(td, "source.ac")
            dst = os.path.join(td, "split.ac")
            lines = [
                "AC3Db", "OBJECT world", "kids 1",
                "OBJECT poly", 'name "ColaDER"', "crease 50.0", "numvert 9",
                "1.0 0 0", "1.5 0 0", "2.0 0 0",
                "2.5 0 0", "3.0 0 0", "3.5 0 0",
                "2.0 0 0", "2.4 0 0", "2.8 0 0",
                "numsurf 3",
                "SURF 0x10", "mat 0", "refs 3", "0 0 0", "1 0 0", "2 0 0",
                "SURF 0x10", "mat 0", "refs 3", "3 0 0", "4 0 0", "5 0 0",
                "SURF 0x10", "mat 0", "refs 3", "6 0 0", "7 0 0", "8 0 0",
                "kids 0",
            ]
            with open(src, "w", encoding="ascii") as fh:
                fh.write("\n".join(lines) + "\n")
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                build_uvj.split_ac(src, dst)
            with open(dst, encoding="ascii") as fh:
                split = fh.read()
        self.assertIn("WARNING: 1 surfaces cross joint", output.getvalue())
        self.assertIn('name "ColaDER_fwd"', split)
        self.assertIn('name "ColaDER_aft"', split)

    def test_positive_tail_lift_produces_expected_nose_down_moment(self):
        body = build_uvj.AERO["PITCH"]
        self.assertIn("<value>-15.47</value>", body)
        self.assertIn("<property>uvjoint/htail-dL-lbs</property>", body)

    def test_lumped_tail_inertia_is_positive_and_falls_as_joint_moves_aft(self):
        values = [tail_inertia_slug_ft2(x) for x in (1.8, 2.0, 2.2, 2.4, 2.6)]
        self.assertTrue(all(math.isfinite(value) and value > 0 for value in values))
        self.assertTrue(all(a > b for a, b in zip(values, values[1:])))

    def test_nominal_joint_inertia_matches_documented_units(self):
        value = tail_inertia_slug_ft2(2.2)
        self.assertAlmostEqual(value, 290.3, delta=1.0)


class JetPlumeClearanceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        sys.path.insert(0, os.path.join(os.path.dirname(HERE), "src"))
        import build_jet
        cls.jet = build_jet

    def test_fixed_nozzle_plume_clears_stabiliser_at_level_tail(self):
        gaps = self.jet.plume_clearance(tail_pitch_deg=0.0)
        self.assertEqual(len(gaps), 2)
        self.assertTrue(all(math.isfinite(gap) and gap > 0.0 for gap in gaps))

    def test_configured_tail_down_limit_keeps_fixed_plume_clear(self):
        gaps = self.jet.plume_clearance(
            joint_x=2.20,
            tail_pitch_deg=-self.jet.JET_TAIL_DOWN_LIMIT_DEG,
            joint_z=0.55,
        )
        self.assertTrue(all(math.isfinite(gap) and gap >= -1e-6 for gap in gaps))

    def test_vectoring_limit_table_preserves_declared_plume_margin(self):
        rows = self.jet.vec_limit_table()
        self.assertEqual([pitch for pitch, _ in rows], list(range(-15, 25, 5)))
        for pitch, allowed_exhaust_angle in rows:
            with self.subTest(tail_pitch=pitch):
                gap = self.jet.vec_clearance(allowed_exhaust_angle, pitch)
                self.assertGreaterEqual(gap, self.jet.VEC_MARGIN_M - 1e-6)

    def test_vectoring_limit_table_is_monotonic_with_tail_pitch(self):
        rows = self.jet.vec_limit_table()
        angles = [angle for _pitch, angle in rows]
        self.assertTrue(all(a <= b for a, b in zip(angles, angles[1:])))

    def test_next_degree_beyond_vector_limit_hits_margin(self):
        for pitch, allowed_exhaust_angle in self.jet.vec_limit_table():
            with self.subTest(tail_pitch=pitch):
                if allowed_exhaust_angle < self.jet.VEC_UP_DEG:
                    next_gap = self.jet.vec_clearance(allowed_exhaust_angle + 1.0, pitch)
                    self.assertLess(next_gap, self.jet.VEC_MARGIN_M + 1e-6)


if __name__ == "__main__":
    unittest.main(verbosity=2)
