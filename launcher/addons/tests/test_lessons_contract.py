#!/usr/bin/env python3
"""Source-level contract for the mga-lessons add-on (fgfs-mga, GPL-2.0-or-later).

Runs without FlightGear: the add-on only reads the aircraft, every lesson file parses and every
graded number names its source, the metrics a lesson asks for are ones the engine produces, the
keyboard shortcut doesn't clash with the other fgfs-mga add-ons, and the report tool accepts a
well-formed result and rejects broken ones. The flights themselves are in lessons-headless-test.sh.
"""
import copy
import json
import pathlib
import re
import subprocess
import sys
import unittest
import xml.etree.ElementTree as ET

REPO = pathlib.Path(__file__).resolve().parents[3]
ADDON = REPO / "launcher/addons/mga-lessons"
ADDONS = REPO / "launcher/addons"
NASAL = {p.name: p.read_text() for p in (ADDON / "Nasal").glob("*.nas")}
MAIN = (ADDON / "addon-main.nas").read_text()
REPORT = ADDON / "tools/lesson_report.py"
sys.path.insert(0, str(ADDON / "tools"))
import lesson_report  # noqa: E402

PATTERN_METRICS = {"ias-kt", "alt-above-field-ft", "path-dev-deg", "crosswind-turn-below-tpa-ft", "crosswind-turn-past-end-ft",
                   "touchdown-past-aim-ft", "nose-wheel-first", "touchdown-drift-deg", "touchdown-centerline-ft",
                   "touchdown-sink-fpm", "bounces", "touchdown-peak-g", "touchdown-sink-pct-of-limit", "tail-wheel-first"}
HOLD_METRICS = {"alt-dev-ft", "hdg-dev-deg", "ias-dev-kt", "mean-vs-fpm", "mean-turn-dpm"}
AUTO_METRICS = {"ias-kt", "rotor-rpm-pct", "rotor-rpm-lowest-pct", "rotor-rpm-highest-pct", "termination-from-point-ft",
                "entry-agl-ft", "flare-ias-kt", "level-groundspeed-kt", "termination-pitch-deg", "termination-drift-deg",
                "termination-rotor-rpm-pct", "touchdown-sink-fpm"}
XC_METRICS = {"xtk-nm", "alt-dev-ft", "trk-dev-deg", "checkpoint-eta-worst-min", "level-at-nm"}
AP_METRICS = {"ias-kt", "intermediate-loc-max", "gs-intercept-alt-dev-ft", "final-loc-max", "final-gs-max",
              "final-mean-vs-fpm", "da-gs-norm", "went-missed", "lowest-below-da-ft", "touchdown-past-threshold-ft"}
METRICS = {"pattern": PATTERN_METRICS, "hold": HOLD_METRICS, "autorotation": AUTO_METRICS, "crosscountry": XC_METRICS,
           "approach": AP_METRICS}
PHASES = {"pattern": {"climb", "downwind", "final"}, "hold": {"hold"}, "autorotation": {"glide"},
          "crosscountry": {"enroute", "cruise"}, "approach": {"intermediate", "final"}}


def lessons():
    for p in sorted((ADDON / "lessons").glob("*.xml")) + sorted((ADDON / "lessons/fleet").glob("*.xml")):
        yield p, ET.parse(p).getroot()


FLEET_DIR = REPO / "launcher/fleet-specs"
sys.path.insert(0, str(FLEET_DIR))
import make_fleet_files  # noqa: E402
FLEET = json.loads((FLEET_DIR / "fleet-specs.json").read_text())


class ReadOnlyTests(unittest.TestCase):
    def test_nasal_writes_only_its_own_properties(self):
        for name, src in list(NASAL.items()) + [("addon-main.nas", MAIN)]:
            for m in re.finditer(r'setprop\(\s*"([^"]+)"', src):
                self.assertTrue(m.group(1).startswith("/sim/mga-lessons"), f"{name} writes {m.group(1)}")
            self.assertNotIn('"/controls/', src, f"{name} names a /controls property")
            self.assertNotRegex(src, r'setprop\(\s*"/(controls|fdm|engines|orientation|position|velocities)',
                                f"{name} writes an aircraft property")
            self.assertNotIn("fgcommand(", src, f"{name} runs FlightGear commands")

    def test_node_writes_go_through_the_lessons_node(self):
        for name, src in NASAL.items():
            for m in re.finditer(r'(\w+)\.set(?:Value|IntValue|BoolValue|DoubleValue)\(', src):
                self.assertIn(m.group(1), {"lessonsN", "n", "p", "node"}, f"{name}: {m.group(0)}")
        self.assertIn('lessonsN = props.globals.getNode("/sim/mga-lessons", 1)', NASAL["engine.nas"])
        self.assertIn('getNode("last-result", 1)', NASAL["engine.nas"])

    def test_timers_stop_and_errors_are_caught(self):
        coach = NASAL["coach.nas"]
        handler = coach[coach.find("win.del = func"):coach.find("};", coach.find("win.del = func"))]
        self.assertIn("uiTimer.stop()", handler)
        self.assertIn("call(canvas.Window.del, [], me)", handler)
        self.assertIn("call(tick, [], nil, nil, err)", NASAL["engine.nas"])
        self.assertIn("if (st == nil) return;", NASAL["engine.nas"])


class LessonFileTests(unittest.TestCase):
    def test_each_lesson_parses_and_cites_its_numbers(self):
        ids = set()
        for p, root in lessons():
            lid = root.findtext("id")
            self.assertTrue(lid, p)
            self.assertNotIn(lid, ids, f"duplicate lesson id {lid}")
            ids.add(lid)
            typ = root.findtext("type")
            self.assertIn(typ, PHASES, p)
            crit = root.findall("criteria/criterion")
            self.assertTrue(crit, p)
            cids = set()
            for c in crit:
                cid = c.findtext("id")
                self.assertNotIn(cid, cids, f"{p.name}: duplicate criterion {cid}")
                cids.add(cid)
                kind = c.findtext("kind")
                self.assertIn(kind, {"band", "event", "report"}, f"{p.name}:{cid}")
                self.assertTrue((c.findtext("source") or "").strip(), f"{p.name}:{cid} has no source")
                metric = c.findtext("metric")
                known = METRICS[typ]
                self.assertIn(metric, known, f"{p.name}:{cid} metric {metric}")
                if kind == "band":
                    self.assertIn(c.findtext("phase"), PHASES[typ], f"{p.name}:{cid}")
                    self.assertTrue(c.findtext("target") is not None or c.findtext("target-from") in {"tpa", "median"},
                                    f"{p.name}:{cid} has no target")
                    self.assertLessEqual(float(c.findtext("low")), 0, f"{p.name}:{cid}")
                    self.assertGreaterEqual(float(c.findtext("high")), 0, f"{p.name}:{cid}")
                if kind == "event":
                    self.assertTrue(c.findtext("min") is not None or c.findtext("max") is not None, f"{p.name}:{cid}")
        fleet = {a["key"] + "-pattern" for a in FLEET["aircraft"] if a["kind"] == "airplane" and a.get("lesson") != "warrior-pattern"}
        self.assertEqual(ids, {"warrior-pattern", "straight-and-level", "r22-autorotation", "warrior-xc-kezm-kmcn",
                               "warrior-ils-kmcn"} | fleet)

    def test_engine_produces_every_metric_a_lesson_uses(self):
        eng = NASAL["engine.nas"]
        for m in PATTERN_METRICS - {"ias-kt", "alt-above-field-ft", "path-dev-deg"}:
            self.assertIn(f'"{m}"', eng, m)
        for key in ("climb:ias-kt", "downwind:alt-above-field-ft", "downwind:ias-kt", "final:ias-kt", "final:path-dev-deg",
                    "hold:alt-dev-ft", "hold:hdg-dev-deg", "hold:ias-dev-kt", "glide:ias-kt", "glide:rotor-rpm-pct",
                    "enroute:xtk-nm", "cruise:alt-dev-ft", "cruise:trk-dev-deg"):
            self.assertIn(f'"{key}"', eng, key)
        for m in AUTO_METRICS - {"ias-kt", "rotor-rpm-pct"}:
            self.assertIn(f'"{m}"', eng, m)
        for m in ("checkpoint-eta-worst-min", "level-at-nm"):
            self.assertIn(f'"{m}"', eng, m)
        for m in AP_METRICS - {"ias-kt"}:
            self.assertIn(f'"{m}"', eng, m)
        for key in ("intermediate:ias-kt", "final:ias-kt"):
            self.assertIn(f'"{key}"', eng, key)

    def test_warrior_numbers_match_their_sources(self):
        root = ET.parse(ADDON / "lessons/warrior-pattern-kezm.xml").getroot()
        c = {x.findtext("id"): x for x in root.findall("criteria/criterion")}
        self.assertEqual(float(c["climb-vy"].findtext("target")), 79)        # MGA Warrior checklist Vy
        self.assertEqual(float(c["final-airspeed"].findtext("target")), 70)  # MGA Warrior checklist final
        self.assertEqual((float(c["final-airspeed"].findtext("low")), float(c["final-airspeed"].findtext("high"))), (-5, 10))
        self.assertEqual(float(c["touchdown-point"].findtext("max")), 400)   # ACS
        self.assertEqual(float(root.findtext("pattern/tpa-agl-ft")), 1000)   # AIM 4-3-3
        self.assertEqual(root.findtext("pattern/direction"), "left")         # KEZM 2 and 20
        self.assertEqual(root.findtext("airport"), "KEZM")


class FleetLessonTests(unittest.TestCase):
    """One pattern lesson per airplane in the fleet table, written by make_fleet_files.py (2026-12-23)."""

    def test_generated_files_are_up_to_date(self):
        r = subprocess.run([sys.executable, str(FLEET_DIR / "make_fleet_files.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_every_fleet_airplane_has_a_pattern_lesson(self):
        ids = {root.findtext("id") for _, root in lessons()}
        launcher = (REPO / "launcher/src/fgfs-mga").read_text()
        names = set(re.search(r'FLEET_NAMES="([^"]+)"', launcher).group(1).split())
        covered = set()
        for a in FLEET["aircraft"]:
            covered |= set(a["fleet"])
            if a["kind"] == "airplane":
                self.assertIn(a.get("lesson", a["key"] + "-pattern"), ids, a["key"])
        self.assertEqual(names, covered, "every fgfs-mga fleet name is in the fleet table")

    def test_landing_rate_limit_is_the_part23_formula(self):
        for a in FLEET["aircraft"]:
            if a["kind"] != "airplane":
                continue
            v = 4.4 * (a["mtow_lb"] / a["wing_area_sqft"]) ** 0.25
            want = round(min(10, max(7, v)) * 60)
            self.assertEqual(make_fleet_files.limit_fpm(a), want, a["key"])
            self.assertTrue(a["mtow_source"] and a["wing_source"], a["key"])
        warrior = [a for a in FLEET["aircraft"] if a["key"] == "warrior"][0]
        self.assertEqual(make_fleet_files.limit_fpm(warrior), 514)          # 2,440 lb / 170 sq ft: 8.56 ft/s
        root = ET.parse(ADDON / "lessons/warrior-pattern-kezm.xml").getroot()
        c = {x.findtext("id"): x for x in root.findall("criteria/criterion")}
        self.assertEqual(float(c["landing-rate"].findtext("max")), 514)
        self.assertEqual(float(root.findtext("spec/limit-sink-fpm")), 514)

    def test_published_speeds_are_graded_and_missing_ones_use_your_own(self):
        for p, root in lessons():
            if not p.parent.name == "fleet":
                continue
            key = p.name[:-len("-pattern.xml")]
            a = [x for x in FLEET["aircraft"] if x["key"] == key][0]
            c = {x.findtext("id"): x for x in root.findall("criteria/criterion")}
            for cid, spec in (("climb-vy", a.get("vy")), ("final-airspeed", a.get("final"))):
                if spec:
                    self.assertEqual(float(c[cid].findtext("target")), spec["kias"], f"{key} {cid}")
                else:
                    self.assertEqual(c[cid].findtext("target-from"), "median", f"{key} {cid}")
            self.assertIn("landing-rate", c, key)
            tri = a["gear"].get("type") == "tricycle" and a["gear"].get("nose") is not None
            self.assertEqual("mains-first" in c, tri, key)
            if a["gear"].get("mains"):
                self.assertEqual([int(m.text) for m in root.findall("gear/main")], a["gear"]["mains"], key)

    def test_engine_reads_the_fleet_folder_and_picks_the_closest_match(self):
        eng = NASAL["engine.nas"]
        self.assertIn('scanDir(base ~ "/lessons/fleet")', eng)
        self.assertIn('if (id == "pattern" or id == "fleet")', eng)
        self.assertIn("size(lm) > best", eng)


class AutorotationNumberTests(unittest.TestCase):
    def test_r22_numbers_match_their_sources(self):
        root = ET.parse(ADDON / "lessons/r22-autorotation.xml").getroot()
        c = {x.findtext("id"): x for x in root.findall("criteria/criterion")}
        self.assertEqual(float(c["glide-airspeed"].findtext("target")), 65)          # R22 POH Sec. 3
        self.assertEqual((float(c["glide-airspeed"].findtext("low")), float(c["glide-airspeed"].findtext("high"))), (-10, 10))  # ACS-15 PH.VI.B.S7
        nr = c["glide-rotor-rpm"]
        self.assertEqual((float(nr.findtext("target")) + float(nr.findtext("low")),
                          float(nr.findtext("target")) + float(nr.findtext("high"))), (97, 110))  # R22 POH Sec. 3
        self.assertEqual(float(c["rotor-rpm-low-limit"].findtext("min")), 90)        # R22 POH Sec. 2, power off
        self.assertEqual(float(c["rotor-rpm-high-limit"].findtext("max")), 110)
        self.assertEqual(float(c["landing-point"].findtext("max")), 200)            # ACS-15 PH.VI.B.S12
        self.assertEqual(float(root.findtext("autorotation/rotor-rpm-100-percent")), 510)  # 459 RPM = 90 %, 561 = 110 %
        self.assertEqual(float(root.findtext("autorotation/flare-agl-ft")), 40)
        self.assertEqual(float(root.findtext("autorotation/level-agl-ft")), 8)


class CrossCountryNumberTests(unittest.TestCase):
    def test_xc_numbers_match_their_sources(self):
        root = ET.parse(ADDON / "lessons/warrior-xc-kezm-kmcn.xml").getroot()
        c = {x.findtext("id"): x for x in root.findall("criteria/criterion")}
        self.assertEqual((float(c["on-route"].findtext("low")), float(c["on-route"].findtext("high"))), (-3, 3))  # PA.VI.A.S5
        self.assertEqual(float(c["checkpoint-eta"].findtext("max")), 5)                                         # PA.VI.A.S6
        self.assertEqual(float(c["cruise-altitude"].findtext("high")), 200)                                     # PA.VI.A.S7
        self.assertEqual(float(c["course-held"].findtext("high")), 15)                                          # PA.VI.A.S7
        alt = float(root.findtext("crosscountry/cruise-altitude-ft"))
        self.assertEqual(alt % 2000, 500)   # westbound (magnetic course 180-359): even thousand + 500 (14 CFR 91.159)
        self.assertEqual([w.findtext("airport") for w in root.findall("crosscountry/waypoint")], ["KEZM", "48A", "KMCN"])


class ApproachNumberTests(unittest.TestCase):
    def test_ils_numbers_match_their_sources(self):
        root = ET.parse(ADDON / "lessons/warrior-ils-kmcn.xml").getroot()
        c = {x.findtext("id"): x for x in root.findall("criteria/criterion")}
        for cid in ("intermediate-localizer", "final-localizer", "final-glideslope"):
            self.assertEqual(float(c[cid].findtext("max")), 0.75)                   # ACS-8C IR.VI.B.S9, S12
        self.assertEqual((float(c["intercept-altitude"].findtext("min")), float(c["intercept-altitude"].findtext("max"))),
                         (-100, 100))                                                # IR.VI.B.S9
        for cid in ("intermediate-airspeed", "final-airspeed"):
            self.assertEqual((float(c[cid].findtext("low")), float(c[cid].findtext("high"))), (-10, 10))  # S9, S12
            self.assertEqual(c[cid].findtext("target-from"), "median")              # "desired airspeed"
        a = root.find("approach")
        # FAA ILS or LOC RWY 5 at KMCN, Amdt 4A 29 OCT 2026
        self.assertEqual(float(a.findtext("frequency-mhz")), 109.5)
        self.assertEqual(a.findtext("ident"), "I-MCN")
        self.assertEqual(float(a.findtext("course-deg")), 54)
        self.assertEqual(float(a.findtext("glideslope-deg")), 3.0)
        self.assertEqual(float(a.findtext("tdze-ft")), 345)
        self.assertEqual(float(a.findtext("da-ft")), 545)
        self.assertEqual(float(a.findtext("da-ft")) - float(a.findtext("tdze-ft")), 200)   # 200 HAT
        self.assertEqual(float(a.findtext("faf-altitude-ft")), 2000)
        self.assertEqual(a.findtext("runway"), "05")
        self.assertEqual(root.findtext("airport"), "KMCN")

    def test_lesson_never_tunes_the_radio(self):
        eng = NASAL["engine.nas"]
        self.assertIn('getprop(p ~ "frequencies/selected-mhz")', eng)    # reads the radio
        self.assertNotRegex(eng, r'setprop\([^)]*(instrumentation|frequencies)')


class KeyTests(unittest.TestCase):
    # Ctrl keys already taken: FlightGear 2024.1 keyboard.xml (A B C G H I J M N P R S T U V W X Z),
    # Generic/hitch-keyboard.xml (O, gliders), and fgfs-mga add-ons on open branches:
    # E mga-efb (PR #21), F mothership formations, K mga-checklist, L mga-fdlas (PR #17), Y mga-wxradar (PR #21),
    # Q and O mga-career (2026-12-18). No Ctrl key is left free.
    TAKEN = {1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26}

    def test_coach_key_is_ctrl_d_and_free(self):
        mine = ET.parse(ADDON / "addon-config.xml").getroot().find("input/keyboard/key")
        self.assertEqual((mine.get("n"), mine.findtext("name")), ("4", "Ctrl-D"))
        self.assertNotIn(4, self.TAKEN)
        for cfg in ADDONS.glob("*/addon-config.xml"):
            if cfg.parent == ADDON:
                continue
            for k in ET.parse(cfg).getroot().iterfind("input/keyboard/key"):
                self.assertNotEqual(k.get("n"), "4", f"{cfg} also binds Ctrl-D")


def sample_result():
    return {
        "schema": "mga-lesson-result/1", "engine": "mga-lessons 0.1.0",
        "lesson": {"id": "warrior-pattern", "version": 1, "title": "Warrior traffic pattern (KEZM)", "type": "pattern"},
        "pilot": "N123MG", "aircraft": {"id": "PA28-161-160", "description": "", "matches_lesson": True},
        "simulator": {"name": "FlightGear", "version": "2024.1.7"},
        "airport": {"icao": "KEZM", "runway": "02", "field_elevation_ft": 303.4, "pattern_altitude_msl_ft": 1303.4, "direction": "left"},
        "target": None, "started_utc": "2027-01-20T15:00:00Z", "finished_utc": "2027-01-20T15:07:00Z",
        "sim_seconds": 420.0, "outcome": "complete", "score": 100, "grade": "meets-standard", "graded_count": 1,
        "phases": [{"phase": "takeoff", "t": 3}],
        "criteria": [
            {"id": "final-airspeed", "label": "70 KIAS on final", "kind": "band", "graded": True, "pass": True,
             "score": 100, "value": 71.0, "unit": "kt", "fraction": 1.0, "min": 65, "max": 80, "source": "x", "weight": 15},
            {"id": "bounces", "label": "Bounces", "kind": "report", "graded": False, "pass": None,
             "score": None, "value": 0, "unit": "", "source": "x", "weight": 1},
        ],
        "metrics": {}, "notes": [], "coaching": [], "fdlas": {"used": False},
    }


class ReportToolTests(unittest.TestCase):
    def test_good_result_passes(self):
        self.assertEqual(lesson_report.check(sample_result()), [])

    def test_broken_results_are_caught(self):
        r = sample_result(); r["schema"] = "other"
        self.assertTrue(lesson_report.check(r))
        r = sample_result(); r["criteria"][0]["pass"] = False
        self.assertTrue(any("meets-standard" in p for p in lesson_report.check(r)))
        r = sample_result(); r["score"] = 140
        self.assertTrue(lesson_report.check(r))
        r = sample_result(); r["criteria"][1]["pass"] = True
        self.assertTrue(any("report line" in p for p in lesson_report.check(r)))
        r = sample_result(); del r["grade"]
        self.assertTrue(lesson_report.check(r))

    def test_history_best_score(self):
        import tempfile
        with tempfile.TemporaryDirectory() as d:
            p = pathlib.Path(d) / "history.jsonl"
            rows = [{"lesson": "warrior-pattern", "score": 70, "grade": "not-yet", "started_utc": "a", "missed": ["x"]},
                    {"lesson": "warrior-pattern", "score": 92, "grade": "meets-standard", "started_utc": "b", "missed": []},
                    {"lesson": "straight-and-level", "score": None, "grade": "incomplete", "started_utc": "c"}]
            p.write_text("\n".join(json.dumps(r) for r in rows) + "\nnot json\n")
            h = lesson_report.history(pathlib.Path(d))
            self.assertEqual(len(h["lessons"]), 3)
            self.assertEqual(h["best"]["warrior-pattern"]["score"], 92)
            self.assertNotIn("straight-and-level", h["best"])
            self.assertEqual(h["meets_standard"], 1)
            out = subprocess.run([sys.executable, str(REPORT), "--json", "--history", d], capture_output=True, text=True, check=True)
            self.assertEqual(json.loads(out.stdout)["best"]["warrior-pattern"]["score"], 92)

    def test_debrief_prints(self):
        text = lesson_report.debrief(sample_result())
        self.assertIn("Meets the standard", text)
        self.assertIn("KEZM runway 02", text)


if __name__ == "__main__":
    unittest.main(verbosity=2)
