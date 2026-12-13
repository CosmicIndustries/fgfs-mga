#!/usr/bin/env python3
"""Source-level lifecycle contract for the checklist add-on."""
import pathlib
import unittest

REPO = pathlib.Path(__file__).resolve().parents[3]
SOURCE = (REPO / "launcher/addons/mga-checklist/addon-main.nas").read_text()


class ChecklistLifecycleTests(unittest.TestCase):
    def test_window_close_stops_periodic_refresh_timer(self):
        handler = SOURCE.split("win.del = func", 1)[1].split(";", 1)[0]
        self.assertIn("if (timer != nil) timer.stop()", handler)
        self.assertIn("win = nil", handler)
        self.assertIn('stateN.setBoolValue("visible", 0)', handler)


if __name__ == "__main__":
    unittest.main(verbosity=2)
