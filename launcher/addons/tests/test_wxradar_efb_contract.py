#!/usr/bin/env python3
"""Source-level contracts for the mga-wxradar and mga-efb add-ons (2026-12-17)."""
import json
import os
import pathlib
import shutil
import re
import subprocess
import sys
import tempfile
import unittest

REPO = pathlib.Path(__file__).resolve().parents[3]
ADDONS = REPO / "launcher/addons"
RADAR = (ADDONS / "mga-wxradar/Nasal/radar.nas").read_text()
SOLVER = (ADDONS / "mga-wxradar/Nasal/solver.nas").read_text()
EFB = (ADDONS / "mga-efb/addon-main.nas").read_text()
# Ctrl keys FlightGear 2024.1's keyboard.xml already uses.
FG_CTRL_KEYS = set("ABCGHNPRSTUVWXZ")


def handler(source, start_marker):
    start = source.find(start_marker)
    assert start != -1, start_marker
    return source[start:source.find("};", start)]


class WindowLifecycle(unittest.TestCase):
    def test_closing_either_window_stops_its_timer(self):
        for name, src in (("radar", RADAR), ("efb", EFB)):
            body = handler(src, "win.del = func")
            self.assertIn("if (timer != nil) timer.stop()", body, name)
            self.assertIn("call(canvas.Window.del, [], me)", body, name)
            self.assertIn("win = nil", body, name)


class ReadOnly(unittest.TestCase):
    def test_efb_writes_only_its_own_state(self):
        writes = re.findall(r'setprop\(\s*"([^"]+)"', EFB)
        self.assertEqual(writes, [], "the flight bag must not set simulator properties")
        self.assertNotIn("route-manager/input", EFB)

    def test_radar_writes_only_its_own_branch(self):
        self.assertNotRegex(RADAR, r'setprop\(\s*"/(?!instrumentation/mga-wxradar)')

    def test_synthetic_solver_never_reads_sim_weather(self):
        # The instructor-cell path (solver.nas, checked against aircraft/weather/radar.py) stays synthetic and
        # labelled; FlightGear's weather is read only by live.nas (2026-12-23, the user asked for real clouds).
        code = "\n".join(l.split("#", 1)[0] for l in (RADAR + SOLVER).splitlines())
        for forbidden in ("rain-norm", "snow-norm", "/environment/clouds", "effectVolumeArray"):
            self.assertNotIn(forbidden, code)
        self.assertIn("SIMULATED", RADAR)

    def test_live_weather_is_read_only_and_default(self):
        live = (ADDONS / "mga-wxradar/Nasal/live.nas").read_text()
        code = "\n".join(l.split("#", 1)[0] for l in live.splitlines())
        self.assertNotRegex(code, r"setprop\(|\.set(Value|DoubleValue|IntValue|BoolValue)\(")
        self.assertNotIn("fgcommand(", code)
        self.assertIn("effectVolumeArray", code)
        self.assertIn("/environment/rain-norm", code)
        self.assertIn('root.setValue("source", "live")', RADAR)
        self.assertIn("scanLive(", RADAR)
        self.assertIn('"LIVE: " ~ lv.source', RADAR)
        # the screen says whether FlightGear's weather is a live METAR or set weather (2026-12-24)
        self.assertIn("weatherSource()", RADAR)
        self.assertIn('getprop("/environment/realwx/metar[0]")', code)   # a path to the METAR node, not the node

    def test_live_solver_unit_tests(self):
        tests = ADDONS / "tests"
        nr = shutil.which("nasal-run") or os.environ.get("NASAL_RUN")
        if not nr:
            self.skipTest("nasal-run not built (tests/nasal-run.c)")
        for test, mod in (("wxradar-live-test.nas", "mga-wxradar/Nasal/live.nas"), ("efb-e6b-test.nas", "mga-efb/Nasal/e6b.nas")):
            r = subprocess.run([nr, str(tests / "nasal-fg-prelude.nas"), str(ADDONS / mod), str(tests / test)],
                               capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)


class Calculator(unittest.TestCase):
    def test_e6b_page_and_fleet_data(self):
        self.assertIn('"E6B"', EFB)
        self.assertIn("pageCalc", EFB)
        self.assertIn('/data/fleet-specs.xml', EFB)
        e6b = (ADDONS / "mga-efb/Nasal/e6b.nas").read_text()
        code = "\n".join(l.split("#", 1)[0] for l in e6b.splitlines())
        self.assertNotIn("getprop(", code)          # pure maths, unit-tested outside FlightGear
        self.assertNotIn("setprop(", code)
        self.assertTrue((ADDONS / "mga-efb/data/fleet-specs.xml").exists())

    def test_from_sim_has_book_cruise_for_the_mga_fleet(self):
        # FROM SIM before takeoff uses the book cruise numbers (board check 2026-12-23), each with a source
        xml = (ADDONS / "mga-efb/data/fleet-specs.xml").read_text()
        for key in ("warrior", "archer", "arrow", "seminole"):
            block = xml.split(f"<key type=\"string\">{key}</key>", 1)[1].split("</aircraft>", 1)[0]
            for tag in ("cruise-ktas", "cruise-gph", "cruise-power", "cruise-source"):
                self.assertIn(f"<{tag} ", block, f"{key} lacks {tag}")
        self.assertIn("E6.chooseInputs(", EFB)
        self.assertIn("calc.src", EFB)


class Keys(unittest.TestCase):
    def test_keys_are_free_and_distinct(self):
        used = {}
        for addon in ("mga-checklist", "mga-wxradar", "mga-efb", "mga-lightbar", "mga-gtn"):
            text = (ADDONS / addon / "addon-config.xml").read_text()
            for key in re.findall(r"<name>Ctrl-([A-Z])</name>", text):
                self.assertNotIn(key, FG_CTRL_KEYS, f"{addon} takes FlightGear's own Ctrl-{key}")
                self.assertNotIn(key, used, f"Ctrl-{key} used by {used.get(key)} and {addon}")
                used[key] = addon
        self.assertEqual(used.get("Y"), "mga-wxradar")
        self.assertEqual(used.get("E"), "mga-efb")


class RadarColours(unittest.TestCase):
    def test_colour_breaks_match_the_python_ppi(self):
        sys.path.insert(0, str(REPO / "aircraft/weather"))
        import render_ppi
        breaks = [b for b, _ in render_ppi._PALETTE if b != float("inf")]
        nasal = [float(x) for x in re.findall(r"if \(dbz < ([\d.]+)\) return", SOLVER)]
        self.assertEqual(breaks, nasal)


class Scenarios(unittest.TestCase):
    def test_xml_scenarios_match_their_json(self):
        tool = ADDONS / "mga-wxradar/tools/scenario_to_xml.py"
        for js in sorted((ADDONS / "mga-wxradar/scenarios").glob("*.json")):
            with tempfile.TemporaryDirectory() as tmp:
                out = pathlib.Path(tmp) / "x.xml"
                subprocess.run([sys.executable, str(tool), str(js), "x.xml"], check=True, capture_output=True, cwd=tmp)
                self.assertEqual(out.read_text(), js.with_suffix(".xml").read_text(), js.name)
            self.assertEqual(json.loads(js.read_text())["source"], "synthetic")

    def test_converter_writes_only_inside_the_current_folder(self):
        tool = ADDONS / "mga-wxradar/tools/scenario_to_xml.py"
        js = sorted((ADDONS / "mga-wxradar/scenarios").glob("*.json"))[0]
        with tempfile.TemporaryDirectory() as tmp:
            inner = pathlib.Path(tmp) / "in"
            inner.mkdir()
            for name in ("../escape.xml", "x.txt"):
                r = subprocess.run([sys.executable, str(tool), str(js), name], capture_output=True, cwd=inner)
                self.assertNotEqual(r.returncode, 0, name)
            self.assertFalse((pathlib.Path(tmp) / "escape.xml").exists())


class Installed(unittest.TestCase):
    def test_installer_and_default_list_carry_both(self):
        install = (REPO / "install.sh").read_text()
        launcher = (REPO / "launcher/src/fgfs-mga").read_text()
        # the installer's add-on loop (it grew mga-menu on 2026-12-23; any later add-on may join it too)
        loop = re.search(r"^for addon in ([^;]*); do", install, re.M)
        self.assertIsNotNone(loop)
        for name in ("mga-wxradar", "mga-efb", "mga-gtn", "mga-lightbar"):
            self.assertIn(name, loop.group(1).split())
        default = re.search(r'^ADDONS="([^"]*)"', launcher, re.M).group(1).split()
        self.assertIn("mga-wxradar", default)
        self.assertIn("mga-efb", default)
        # mga-gtn and mga-lightbar are installed (the loop above) but were never in the default ADDONS on main;
        # they load with --addons. Whether they should load by default is open (CHANGELOG 2026-12-23).


if __name__ == "__main__":
    unittest.main(verbosity=2)
