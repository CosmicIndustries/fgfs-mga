#!/usr/bin/env python3
"""Checklist files and the logbook setup add-on: generated files match the generator, parse,
use only FlightGear condition elements, and cover the fleet."""
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET

REPO = pathlib.Path(__file__).resolve().parents[3]
ADDON = REPO / "launcher/addons/mga-checklist"
TOOLS = ADDON / "tools"
LAUNCHER = (REPO / "launcher/src/fgfs-mga").read_text()
COND_TAGS = {"condition", "and", "or", "not", "equals", "less-than", "greater-than", "property", "value"}

sys.path.insert(0, str(TOOLS))
from authored import AIRCRAFT  # noqa: E402


def fleet_ids():
    """Aircraft ids from fgfs-mga's fleet_map (folder id pairs)."""
    body = LAUNCHER[LAUNCHER.index("fleet_map() {"):LAUNCHER.index("*) return 1 ;;", LAUNCHER.index("fleet_map() {"))]
    return {m.group(2) for m in re.finditer(r'echo "(\S+) (\S+)"', body)}


class ChecklistFileTests(unittest.TestCase):
    def test_generator_reproduces_committed_files(self):
        with tempfile.TemporaryDirectory() as d:
            subprocess.run([sys.executable, str(TOOLS / "make-checklist.py"), "--authored", d],
                           check=True, capture_output=True)
            for plane in AIRCRAFT.values():
                name = plane["id"] + ".xml"
                self.assertEqual((pathlib.Path(d) / name).read_text(), (ADDON / "checklists" / name).read_text(),
                                 f"{name} is stale: run tools/make-checklist.py --authored checklists")

    def test_every_file_parses_and_uses_condition_elements_only(self):
        for f in sorted((ADDON / "checklists").glob("*.xml")):
            root = ET.parse(f).getroot()
            self.assertTrue(list(root.iter("checklist")), f"{f.name} has no checklist")
            for cond in root.iter("condition"):
                for e in cond.iter():
                    self.assertIn(e.tag, COND_TAGS, f"{f.name}: <{e.tag}> in a condition")
                for p in cond.iter("property"):
                    self.assertTrue(p.text and not p.text.startswith("/") and " " not in p.text, f"{f.name}: {p.text!r}")
            for item in root.iter("item"):
                self.assertTrue((item.findtext("name") or "").strip(), f"{f.name}: item without a name")

    def test_authored_aircraft_are_fleet_aircraft(self):
        ids = fleet_ids()
        for plane in AIRCRAFT.values():
            self.assertIn(plane["id"], ids, f"{plane['id']} isn't an fgfs-mga fleet aircraft id")

    def test_fleet_checklist_coverage_is_known(self):
        have = {f.stem for f in (ADDON / "checklists").glob("*.xml")}
        # Use the checklist their own package ships: 182S/T (tied already), An-2; the MGA PA28
        # variants get the PA28 package's Warrior list, the PA44-180 and its G1000 NXi variant
        # (PA44-180-nxi-set.xml includes PA44-180-set.xml) the Seneca II's.
        own = {"c182s", "an2", "PA28-181-MGA", "PA28-181-MGA-trainer", "PA28R-201", "PA44-180", "PA44-180-nxi"}
        # Still without a checklist written for them (next round): the Cosmic-built Citabria,
        # Decathlon, AT-502B and AT-802 ship none; the R44 wasn't in the Nov 25 survey; the Cabri G2
        # (fleet round 4) has no checklist written yet, and the R22's would be wrong for it.
        known_gaps = {"raven", "citabria", "decathlon", "at502b", "at802", "Cabri-G2"}
        self.assertEqual(fleet_ids() - have - own, known_gaps)

    def test_written_checklists_name_their_source(self):
        for plane in AIRCRAFT.values():
            text = (ADDON / "checklists" / (plane["id"] + ".xml")).read_text()
            self.assertIn("written from", text)
            self.assertIn("Not a substitute for the aircraft's own flight manual", text)


class PruneContractTests(unittest.TestCase):
    SRC = (ADDON / "addon-main.nas").read_text()

    def test_missing_property_ties_are_dropped_before_the_window_uses_them(self):
        show = self.SRC[self.SRC.index("var show = func"):]
        self.assertLess(show.index("prune();"), show.index("call(build"))
        prune = self.SRC[self.SRC.index("var prune = func"):self.SRC.index("var oneValue")]
        self.assertIn("props.globals.getNode(p) == nil", prune)
        self.assertIn("it.cond.remove();", prune)
        self.assertIn('stateN.setIntValue("untied", dropped);', prune)
        self.assertIn('getprop("/sim/signals/fdm-initialized")', prune)


class LogbookAddonTests(unittest.TestCase):
    LB = REPO / "launcher/addons/mga-logbook"

    def test_metadata_parses(self):
        root = ET.parse(self.LB / "addon-metadata.xml").getroot()
        self.assertEqual(root.findtext("addon/identifier"), "org.cosmicindustries.mga-logbook")

    def test_type_table_covers_the_fleet(self):
        src = (self.LB / "addon-main.nas").read_text()
        table = src[src.index("var FLEET = {"):src.index("};", src.index("var FLEET = {"))]
        listed = set(re.findall(r'"([^"]+)":', table))
        self.assertFalse(fleet_ids() - listed, f"fleet ids missing from mga-logbook: {sorted(fleet_ids() - listed)}")

    def test_loaded_before_logbook(self):
        line = next(l for l in LAUNCHER.splitlines() if l.startswith("ADDONS="))
        names = line.split('"')[1].split()
        self.assertLess(names.index("mga-logbook"), names.index("Logbook"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
