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

    def test_positive_tail_lift_produces_expected_nose_down_moment(self):
        body = build_uvj.AERO["PITCH"]
        self.assertIn(
            "<value>-15.47</value><property>uvjoint/htail-dL-lbs</property>",
            body,
        )

    def test_lumped_tail_inertia_is_positive_and_falls_as_joint_moves_aft(self):
        values = [tail_inertia_slug_ft2(x) for x in (1.8, 2.0, 2.2, 2.4, 2.6)]
        self.assertTrue(all(math.isfinite(value) and value > 0 for value in values))
        self.assertTrue(all(a > b for a, b in zip(values, values[1:])))

    def test_nominal_joint_inertia_matches_documented_units(self):
        value = tail_inertia_slug_ft2(2.2)
        self.assertAlmostEqual(value, 123.9, delta=1.0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
