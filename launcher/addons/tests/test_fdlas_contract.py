#!/usr/bin/env python3
"""Source-level contract for the mga-fdlas add-on (no FlightGear needed).

The end-to-end check, a headless FlightGear flying a circuit with the recorder on, is
launcher/addons/tests/fdlas-headless-test.sh.
"""
import pathlib
import re
import unittest
import xml.etree.ElementTree as ET

REPO = pathlib.Path(__file__).resolve().parents[3]
ADDON = REPO / "launcher/addons/mga-fdlas"
NASAL = sorted(ADDON.glob("Nasal/*.nas")) + [ADDON / "addon-main.nas"]


def strip_comments(src):
    return "\n".join(line.split("#", 1)[0] for line in src.splitlines())


class FdlasAddonTests(unittest.TestCase):
    def test_every_xml_file_parses(self):
        for f in ADDON.rglob("*.xml"):
            with self.subTest(f=f.name):
                ET.parse(f)

    def test_main_loads_files_that_exist(self):
        main = (ADDON / "addon-main.nas").read_text()
        names = re.findall(r'"([a-z]+\.nas)"', main)
        self.assertEqual(sorted(names), ["live.nas", "monitor.nas", "recorder.nas"])
        for n in names:
            self.assertTrue((ADDON / "Nasal" / n).is_file(), n)

    def test_reads_the_aircraft_never_writes_it(self):
        for f in NASAL:
            code = strip_comments(f.read_text())
            with self.subTest(f=f.name):
                self.assertNotIn("setprop(", code)
                self.assertNotIn("fgcommand(", code)
                # live.nas may write to the add-on-owned /sim/fdlas/live subtree,
                # never to aircraft/FDM properties.
                if f.name == "live.nas":
                    self.assertIn('var n = fdlasN.getNode("live", 1)', code)
                allowed_writers = ("fdlasN", "p", "stateN", "n") if f.name == "live.nas" else ("fdlasN", "p", "stateN")
                for match in re.finditer(r'(\\w+)\\.set(?:Value|BoolValue|IntValue|DoubleValue)\\(', code):
                    self.assertIn(match.group(1), allowed_writers, f"{f.name} writes through {match.group(1)}")

    def test_no_vector_or_hash_used_as_a_boolean_default(self):
        # "x or []" aborts a Nasal script ("non-scalar used in boolean context")
        for f in NASAL:
            with self.subTest(f=f.name):
                self.assertIsNone(re.search(r"\bor\s*[\[{]", strip_comments(f.read_text())))

    def test_pa28_profile_maps_the_tricycle_gear(self):
        root = ET.parse(ADDON / "config/aircraft/pa28.xml").getroot()
        gear = {int(g.findtext("index")): g.findtext("role") for g in root.findall("gear")}
        self.assertEqual(gear, {0: "nose", 1: "main", 2: "main"})
        self.assertIn("pa28", [m.text for m in root.findall("match")])
        self.assertEqual(len(root.find("reference")), 0, "reference values need a cited POH source first")

    def test_profiles_carry_only_the_published_gear_limit(self):
        # The only severity number a profile may carry is the type's landing-gear design sink rate, written
        # by launcher/fleet-specs/make_fleet_files.py with its source (14 CFR 23.473(d) / 27.725). No g limits.
        for f in ADDON.glob("config/aircraft/*.xml"):
            with self.subTest(f=f.name):
                root = ET.parse(f).getroot()
                tags = [e.tag for e in root.iter()]
                self.assertFalse([t for t in tags if "hard" in t or t.endswith("-g")])
                limits = [t for t in tags if "limit" in t]
                if f.name.startswith("fleet-"):
                    self.assertEqual(sorted(limits), ["limit-sink-fpm", "limit-sink-source"])
                    self.assertIn("23.473" if "27.725" not in root.findtext("reference/limit-sink-source") else "27.725",
                                  root.findtext("reference/limit-sink-source"))
                else:
                    self.assertEqual(limits, [])

    def test_ctrl_l_does_not_clash_with_the_checklist(self):
        mine = ET.parse(ADDON / "addon-config.xml").getroot().find("input/keyboard/key").get("n")
        theirs = ET.parse(REPO / "launcher/addons/mga-checklist/addon-config.xml").getroot().find("input/keyboard/key").get("n")
        self.assertEqual(mine, "12")
        self.assertNotEqual(mine, theirs)

    def test_record_has_only_schema_root_fields(self):
        # Open-FOQA telemetry-v0.1 forbids extra root fields
        rec = (ADDON / "Nasal/recorder.nas").read_text()
        body = rec[rec.index("var record = func"):rec.index("# --------------------------------------------------------------- files")]
        roots = set(re.findall(r"""['",{]\s*\\?"(schema_version|timestamp_ns|source|aircraft|flight_state|imu|derived|quality|time)\\?"\s*:""", body))
        allowed = {"schema_version", "timestamp_ns", "source", "aircraft", "flight_state", "imu", "derived", "quality", "time"}
        self.assertTrue(roots <= allowed)
        self.assertTrue({"schema_version", "timestamp_ns", "source"} <= roots)

    def test_installed_and_loaded_by_default(self):
        self.assertIn("launcher/addons/mga-fdlas", (REPO / "install.sh").read_text())
        launcher = (REPO / "launcher/src/fgfs-mga").read_text()
        self.assertRegex(launcher, r'\nADDONS="[^"]*\bmga-fdlas\b')

    def test_test_driver_is_not_installed(self):
        self.assertNotIn("fdlas-driver", (REPO / "install.sh").read_text())


if __name__ == "__main__":
    unittest.main(verbosity=2)
