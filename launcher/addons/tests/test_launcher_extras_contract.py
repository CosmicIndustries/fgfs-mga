#!/usr/bin/env python3
"""Source-level regression guards for reset-safe launcher-extras Nasal behavior."""
import pathlib
import unittest

REPO = pathlib.Path(__file__).resolve().parents[3]
SOURCE = (REPO / "launcher/addons/mga-launcher-extras/addon-main.nas").read_text()
LAUNCHER_PATCH = (REPO / "flightgear-2024.1.7/flightgear-launcher-mga-gui.patch").read_text()


class LauncherExtrasContractTests(unittest.TestCase):
    def test_seat_offsets_use_a_captured_base_not_the_previous_applied_value(self):
        self.assertIn("var seat_base = nil;", SOURCE)
        self.assertIn('seat_base = [cfg.getValue("y-offset-m") or 0, cfg.getValue("z-offset-m") or 0];', SOURCE)
        self.assertIn('var y = seat_base[0] + up;', SOURCE)
        self.assertIn('var z = seat_base[1] - fwd;', SOURCE)
        self.assertNotIn('var y = cfg.getValue("y-offset-m") or 0;', SOURCE)

    def test_start_timer_is_stopped_before_a_new_reset_start_sequence(self):
        start = SOURCE.index("var apply_start = func")
        stop = SOURCE.index("if (start_timer != nil) { start_timer.stop(); start_timer = nil; }", start)
        running_check = SOURCE.index('if (getprop("/engines/engine[0]/running"))', start)
        self.assertLess(stop, running_check)

    def test_fuel_fraction_is_clamped_to_supported_range(self):
        self.assertIn('var f = math.max(0.0, math.min(1.0, requested));', SOURCE)

    def test_payload_report_uses_actual_assigned_weight(self):
        self.assertIn("actual += each;", SOURCE)
        self.assertIn("actual, lb, size(hits)", SOURCE)
        self.assertIn("(station limits applied)", SOURCE)

    def test_launcher_addon_registration_is_idempotent(self):
        # LaunchConfig::setArg appends. The patched launcher must check pending arguments and
        # collapse duplicate saved module paths before they reach FlightGear's AddonManager.
        self.assertIn("m_config->values()", LAUNCHER_PATCH)
        self.assertIn("normalizedAddonPath", LAUNCHER_PATCH)
        self.assertIn("seenAddonPaths", LAUNCHER_PATCH)
        self.assertIn("addonPathsAlreadyQueued", LAUNCHER_PATCH)


if __name__ == "__main__":
    unittest.main(verbosity=2)
