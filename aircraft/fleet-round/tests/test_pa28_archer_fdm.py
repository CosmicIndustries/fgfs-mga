#!/usr/bin/env python3
"""Static wiring checks for the MGA PA-28-181 Archer FDM override."""

from pathlib import Path
import unittest
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[3]
PA28 = ROOT / "aircraft" / "fleet-round" / "built" / "PA28"


class ArcherFDMTests(unittest.TestCase):
    def test_archer_set_uses_its_own_fdm(self):
        root = ET.parse(PA28 / "PA28-181-MGA-set.xml").getroot()
        self.assertEqual(root.findtext("./sim/aero"), "PA28-181-MGA")

    def test_trainer_inherits_archer_set(self):
        root = ET.parse(PA28 / "PA28-181-MGA-trainer-set.xml").getroot()
        self.assertEqual(root.attrib.get("include"), "PA28-181-MGA-set.xml")

    def test_archer_fdm_selects_custom_fcs(self):
        root = ET.parse(PA28 / "PA28-181-MGA.xml").getroot()
        systems = {node.attrib.get("file") for node in root.findall("system")}
        self.assertIn("pa28-fcs-mga", systems)
        self.assertNotIn("pa28-fcs", systems)

    def test_archer_iii_aileron_travel_matches_tcds(self):
        root = ET.parse(PA28 / "Systems" / "pa28-fcs-mga.xml").getroot()
        channel = root.find("./channel[@name='Ailerons']")
        self.assertIsNotNone(channel)
        surfaces = channel.findall("./aerosurface_scale")
        self.assertEqual(len(surfaces), 2)
        for surface in surfaces:
            travel = surface.find("range")
            self.assertIsNotNone(travel)
            self.assertAlmostEqual(float(travel.findtext("min")), -25.0)
            self.assertAlmostEqual(float(travel.findtext("max")), 12.5)

    def test_archer_control_profile_has_no_added_aileron_smoothing(self):
        path = ROOT / "aircraft" / "fleet-round" / "tools" / "round3" / "set_schemes.py"
        source = path.read_text(encoding="utf-8")
        for aircraft in ("PA28-181-MGA", "PA28-181-MGA-trainer"):
            self.assertIn(f'"{aircraft}": {{"aileron": stick(0.04, 0.15, 0.0)', source)


    def test_installer_expands_shell_parameters_and_source_arrays(self):
        path = ROOT / "aircraft" / "fleet-round" / "tools" / "round3" / "install_archer_fdm.sh"
        source = path.read_text(encoding="utf-8")
        self.assertNotIn(r"\\${", source)
        self.assertIn('for rel in "${required_source[@]}"; do', source)
        self.assertIn('for rel in "${required_base[@]}"; do', source)


if __name__ == "__main__":
    unittest.main()
