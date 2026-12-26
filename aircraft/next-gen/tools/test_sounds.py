#!/usr/bin/env python3
"""The jets' engine sound files under FlightGear's own volume rules (SimGear 2024.1.7, copied in
aircraft/real-sounds/tests/sg_xmlsound.py): the jet roar, the afterburner rumble and the scramjet are
quieter in the cockpit than outside, never louder, and the roar starts at N1 25. Standard library only."""
import glob
import os
import sys
import unittest
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
BUILT = os.path.join(HERE, "..", "built")
sys.path.insert(0, os.path.join(HERE, "..", "..", "real-sounds", "tests"))
import sg_xmlsound as sg  # noqa: E402

FILES = sorted(glob.glob(os.path.join(BUILT, "*", "Sounds", "engines-sound.xml")))
INSIDE = "/sim/current-view/internal"


def sounds(path):
    return {e.findtext("name"): e for e in ET.parse(path).getroot().find("fx")}


def props(**kw):
    p = {"/engines/engine[0]/n1": 0.0, "/engines/engine[0]/n2": 0.0, "/engines/engine[0]/thrust_lb": 0.0,
         "/fdm/jsbsim/fcs/burner-pos-0": 0.0, INSIDE: 0.0}
    p.update(kw)
    return p


class JetSoundLevels(unittest.TestCase):
    def test_found_the_jets(self):
        self.assertGreaterEqual(len(FILES), 10)

    def test_no_negative_factor(self):
        for f in FILES:
            for el in ET.parse(f).iter("factor"):
                self.assertGreaterEqual(float(el.text), 0.0, f)

    def test_roar_is_muffled_in_the_cockpit(self):
        for f in FILES:
            fx = sounds(f).get("roar-0")
            if fx is None:
                continue
            for n1 in (40.0, 60.0, 80.0, 100.0):
                out = sg.volume(fx, props(**{"/engines/engine[0]/n1": n1}))
                inn = sg.volume(fx, props(**{"/engines/engine[0]/n1": n1, INSIDE: 1.0}))
                self.assertGreater(out, 0.0, (f, n1))
                self.assertAlmostEqual(inn, 0.45 * out, places=6, msg=(f, n1))

    def test_roar_follows_n1_from_25(self):
        for f in FILES:
            fx = sounds(f).get("roar-0")
            if fx is None:
                continue
            self.assertEqual(sg.volume(fx, props(**{"/engines/engine[0]/n1": 25.0})), 0.0, f)
            self.assertAlmostEqual(sg.volume(fx, props(**{"/engines/engine[0]/n1": 60.0})), 0.012 * 60 - 0.3, places=4, msg=f)
            self.assertAlmostEqual(sg.volume(fx, props(**{"/engines/engine[0]/n1": 110.0})), 1.0, places=6, msg=f)

    def test_burner_and_scramjet_are_muffled_in_the_cockpit(self):
        cases = (("burner-0", "/fdm/jsbsim/fcs/burner-pos-0", (0.25, 0.5, 1.0)),
                 ("scram-0", "/engines/engine[0]/thrust_lb", (5000.0, 15000.0, 30000.0)))
        seen = 0
        for f in FILES:
            s = sounds(f)
            for name, prop, values in cases:
                fx = s.get(name)
                if fx is None:
                    continue
                seen += 1
                for v in values:
                    out = sg.volume(fx, props(**{prop: v}))
                    inn = sg.volume(fx, props(**{prop: v, INSIDE: 1.0}))
                    self.assertGreater(out, 0.0, (f, name, v))
                    self.assertAlmostEqual(inn, 0.45 * out, places=6, msg=(f, name, v))
        self.assertGreater(seen, 0)


if __name__ == "__main__":
    unittest.main()
