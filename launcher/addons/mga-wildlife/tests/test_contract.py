#!/usr/bin/env python3
"""Static checks for the mga-wildlife add-on (fgfs-mga, GPL-2.0-or-later). No FlightGear needed.

python3 launcher/addons/mga-wildlife/tests/test_contract.py
"""
import json
import re
import subprocess
import sys
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ADDON = Path(__file__).resolve().parents[1]
REPO = ADDON.parents[2]


def nasal(name):
    return (ADDON / "Nasal" / name).read_text()


class Contract(unittest.TestCase):
    def test_models_built(self):
        r = subprocess.run([sys.executable, str(ADDON / "tools" / "build_models.py"), "--check"],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_xml_parses(self):
        for p in list(ADDON.glob("*.xml")) + list(ADDON.glob("gui/dialogs/*.xml")) + list(ADDON.glob("Models/slots/*.xml")) \
                + list(ADDON.glob("tests/wildlife-probe/*.xml")):
            ET.parse(p)

    def test_identifier(self):
        ident = ET.parse(ADDON / "addon-metadata.xml").getroot().findtext("addon/identifier")
        self.assertEqual(ident, "org.cosmicindustries.mga-wildlife")

    def test_slot_counts_match(self):
        m = re.search(r'SLOT_COUNT = \{"sparrow": (\d+), "dragonfly": (\d+), "swarm": (\d+)\}', nasal("wildlife.nas"))
        built = {k: len(list((ADDON / "Models" / "slots").glob(k + "-*.xml"))) for k in ("sparrow", "dragonfly", "swarm")}
        self.assertEqual((int(m[1]), int(m[2]), int(m[3])), (built["sparrow"], built["dragonfly"], built["swarm"]))

    def test_no_placing_around_the_aircraft(self):
        # The user asked for real populations: the add-on must not place animals relative to the
        # aircraft. Only the bench probe may (tests/wildlife-probe/demo.nas).
        w = nasal("wildlife.nas")
        self.assertNotIn("aircraft_position", w)
        self.assertNotIn("apply_course_distance", w)
        self.assertNotIn('"demo"', w)
        self.assertIn("DENSITY_KM2", w)
        self.assertIn("cell_rng", w)

    def test_birds_near_an_airfield(self):
        # Board run at 06aa6c8: no birds seen at KEZM, because only house sparrows were counted
        # (2 per km2 over open ground: about one flock in reach). A pilot on an airfield sees small
        # birds: at least 10 flying within 400 m over open ground, and some over forest.
        w = nasal("wildlife.nas")
        row = re.search(r'"sparrow":\s*\{([^}]*)\}', w[w.index("var DENSITY_KM2"):])[1]
        dens = {k: float(v) for k, v in re.findall(r"(\w+):\s*([\d.]+)", row)}
        self.assertGreaterEqual(dens["open"] * 3.1416 * 0.4 ** 2, 10)
        self.assertGreater(dens["forest"], 0)
        self.assertGreaterEqual(int(re.search(r'LOAD_M = \{ "sparrow": (\d+)', w)[1]), 400)   # out to the draw range

    def test_probe_limits_match_species(self):
        w = nasal("wildlife.nas")
        probe = (ADDON / "tests" / "wildlife-probe" / "addon-main.nas").read_text()
        for kind in ("sparrow", "dragonfly", "swarm"):
            block = w[w.index('"%s": {' % kind):]
            lim = re.search(r"kernel\.Limits\(([\d.]+), ([\d.]+),", block)
            pl = re.search(r"%s: \[([\d.]+), ([\d.]+)\]" % kind, probe)
            self.assertEqual((float(lim[1]), float(lim[2])), (float(pl[1]), float(pl[2])), kind)

    def test_kernel_reference_limits_match_species(self):
        ref = (ADDON / "tests" / "make_kernel_reference.py").read_text()
        w = nasal("wildlife.nas")
        self.assertIn("SpeciesMotionLimits(13.0, 8.0, 200.0, 25.0)", ref)
        self.assertIn("kernel.Limits(13.0, 8.0, 200.0, 25.0)", w)
        self.assertIn("FlockConfig(12.0, 1.2, 1.6, 0.8, 0.45)", ref)
        self.assertIn("kernel.FlockConfig(12.0, 1.2, 1.6, 0.8, 0.45)", w)

    def test_menu_dialog(self):
        menu = (ADDON / "addon-menubar-items.xml").read_text()
        self.assertIn("<dialog-name>mga-wildlife</dialog-name>", menu)
        self.assertEqual(ET.parse(ADDON / "gui/dialogs/mga-wildlife.xml").getroot().findtext("name"), "mga-wildlife")

    def test_loaded_by_default(self):
        src = (REPO / "launcher/src/fgfs-mga").read_text()
        self.assertRegex(src, r'(?m)^ADDONS="[^"]* mga-wildlife[ "]')
        bundle = (REPO / "launcher/install-fgfs-mga.sh").read_text()
        self.assertRegex(bundle, r'(?m)^ADDONS="[^"]* mga-wildlife[ "]', "run launcher/build.sh")

    def test_installed_without_tests_or_tools(self):
        inst = (REPO / "install.sh").read_text()
        self.assertIn("FlightGear-2024.1-Addons-MGA/mga-wildlife/", inst)
        self.assertIn("! -path '*/tests/*'", inst[inst.index("mga-wildlife"):])

    def test_board_check(self):
        checks = json.loads((REPO / "launcher/board-checks.json").read_text())["checks"]
        c = [x for x in checks if x["id"] == "wildlife"]
        self.assertEqual(len(c), 1)
        self.assertIn("warrior", c[0]["args"])

    def test_no_ufo_no_snapping(self):
        # Architecture rule: no UFO FDM, and positions only ever integrate velocity.
        w = nasal("wildlife.nas") + nasal("kernel.nas")
        self.assertNotIn("ufo", w.lower().replace("no ufo", ""))
        self.assertEqual(len(re.findall(r"\.pos = ", nasal("kernel.nas"))), 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
