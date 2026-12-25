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
        row = re.search(r'SLOT_COUNT = \{([^}]*)\}', nasal("wildlife.nas"))[1]
        want = {k: int(v) for k, v in re.findall(r'"(\w+)": (\d+)', row)}
        kinds = ("sparrow", "dragonfly", "swarm", "deer", "coyote", "frog", "tvulture", "bvulture", "hog", "turkey", "rabbit", "egg", "dolphin", "whale", "santa")
        self.assertEqual(sorted(want), sorted(kinds))
        built = {k: len(list((ADDON / "Models" / "slots").glob(k + "-*.xml"))) for k in kinds}
        self.assertEqual(want, built)

    def test_santa_plane(self):
        # The user's Christmas Easter egg: Rudolph leads eight reindeer pulling Santa's plane (no sleigh), on
        # December 24 and 25 only unless the Test button sends it, clear of the aircraft.
        n = nasal("santa.nas")
        for marker in ['ymd[1] == 12 and (ymd[2] == 24 or ymd[2] == 25)', 'var SPEED = 40.0;', 'var ABOVE_M = 60.0;',
                       'var MIN_AGL_M = 150.0;', 'var test_ahead = func', '/sim/mga-seasons/red-nose/enabled']:
            self.assertIn(marker, n)
        ac = (ADDON / "Models" / "santa-plane.ac").read_text()
        names = re.findall(r'name "([^"]+)"', ac)
        self.assertEqual(sum(1 for x in names if x.endswith("Body")), 9)
        for part in ("RudolphNose", "RudolphGlow", "Santa", "Plane", "Harness"):
            self.assertIn(part, names)
        self.assertFalse([x for x in names if "Sleigh" in x or "Rope" in x])
        nose = [l for l in ac.splitlines() if l.startswith('MATERIAL "nose_red"')][0]
        self.assertNotIn("emis 0 0 0", nose)
        slot = (ADDON / "Models" / "slots" / "santa-00.xml").read_text()
        self.assertIn("santa[0]/red-nose", slot)
        self.assertEqual(slot.count("gallop-"), 36)
        self.assertIn("mgaWildlife.santa.test_ahead()", (ADDON / "gui" / "dialogs" / "mga-wildlife.xml").read_text())

    def test_ground_animals_real_numbers(self):
        g = nasal("ground.nas")
        def dens(kind):
            block = g[g.index('"%s": {' % kind):]
            row = re.search(r"density: \{([^}]*)\}", block)[1]
            return {k: float(v) for k, v in re.findall(r"(\w+): ([\d.]+)", row)}
        d = dens("deer")
        # Coastal Plain mean 19.5 per square mile = 7.5 per km2 (Jones Center); habitat spread around it
        self.assertAlmostEqual(d["unknown"], 7.5)
        self.assertTrue(5 <= (d["forest"] + d["open"] + d["scrub"] + d["wet"]) / 4 <= 10)
        self.assertEqual(d["water"], 0)
        c = dens("coyote")
        self.assertAlmostEqual(c["open"], 0.5)            # about one per square mile (UGA Warnell)
        r = dens("rabbit")
        self.assertAlmostEqual(r["open"], round(0.46 * 247.105))   # 0.46 per acre, the published low end
        self.assertEqual(r["water"], 0)
        self.assertIn("in_range", g)
        self.assertIn("Hawaii", g)
        # no ground animal placed around the aircraft except the window's test button (by lat/lon); the
        # Easter eggs (a holiday joke, by the runway) are the one thing laid out from a point
        pop = g[:g.index("# ---- Easter Sunday")] + g[g.index("# ---- per frame"):]
        self.assertNotIn("aircraft_position", pop)
        self.assertNotIn("apply_course_distance", pop)

    def test_songbird_colour_swaps(self):
        w = nasal("wildlife.nas")
        for text in ("Partners in Flight Population Estimates Database", "EltonTraits", "pif: 14000000", "pif: 15733230",
                     "var GEORGIA = "):
            self.assertIn(text, w)
        slot = (ADDON / "Models" / "slots" / "sparrow-00.xml").read_text()
        for role in ("back", "head", "belly", "bib", "wing"):
            self.assertIn("sparrow[0]/%s-r" % role, slot)

    def test_sea_life_real_numbers(self):
        m = nasal("marine.nas")
        # each zone's source figure is written beside it, and the derived density follows from it
        for text in ("9,121", "194 counted", "129 different whales", "64,587", "11,278", "50 CFR 224.103", "50 CFR 216.19"):
            self.assertIn(text, m)
        self.assertIn("rule_m: 460", m)          # 500 yards
        self.assertIn("rule_m: 305", m)          # 1,000 ft
        self.assertIn("season: [11, 15, 4, 15]", m)   # right whales Nov 15 to Apr 15
        # the population is drawn over the disc around you, never laid out along your heading (only the
        # Test sea life button places animals ahead of you)
        pop = m[m.index("var populate = func"):m.index("# ---- swimming and breathing")]
        self.assertNotIn("heading-deg", pop)
        self.assertNotIn("apply_course_distance(hd", pop)
        credits = (ADDON / "Models" / "CREDITS.md").read_text()
        self.assertIn("quaternius.com/packs/animatedfish.html", credits)

    def test_ground_probe_limits_match(self):
        g = nasal("ground.nas")
        probe = (ADDON / "tests" / "wildlife-probe" / "addon-main.nas").read_text()
        lim = {k: float(v) for k, v in re.findall(r"(\w+): ([\d.]+)", re.search(r"GLIM = \{([^}]*)\}", probe)[1])}
        for kind in ("deer", "coyote", "hog", "rabbit"):
            block = g[g.index('"%s": {' % kind):]
            self.assertEqual(float(re.search(r"run: ([\d.]+)", block)[1]), lim[kind], kind)
        self.assertEqual(lim["turkey"], 13.0)            # a flushed turkey flies at 13 m/s
        self.assertIn("13.0 : sp.run", g)

    def test_fence_file_format_matches_tool(self):
        tool = (REPO / "launcher/src/fgfs-mga-fences").read_text()
        g = nasal("ground.nas")
        self.assertIn('"F %s %.2f %d %d %s"', tool)
        self.assertIn('"M %s %.7f %.7f %s"', tool)
        self.assertIn("F <type> <height_m> <deer 0/1> <coyote 0/1>", g)
        src = (REPO / "launcher/src/fgfs-mga").read_text()
        self.assertIn("/sim/mga-wildlife/fence-file=", src)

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

    def test_baked_frames_match_nasal(self):
        # tools/quaternius_models.py and ground.nas must agree on the frame layout, and the models must hold
        # every frame (32 per animal: does and bucks in the deer file, the coyote in its own).
        tool = (ADDON / "tools" / "quaternius_models.py").read_text()
        g = nasal("ground.nas")
        eat = re.search(r"EAT_T = (\[[^\]]*\])", tool).group(1)
        self.assertIn("var EAT_T = %s;" % eat, g)
        nw, ng, nj = re.search(r"N_WALK, N_GALLOP, N_JUMP = (\d+), (\d+), (\d+)", tool).groups()
        self.assertIn("var N_WALK = %s; var N_GALLOP = %s; var N_JUMP = %s;" % (nw, ng, nj), g)
        self.assertEqual(1 + 9 + int(nw) + int(ng) + int(nj), 32)
        deer = (ADDON / "Models" / "white-tailed-deer.ac").read_text()
        coy = (ADDON / "Models" / "coyote.ac").read_text()
        for pre, text in (("doe", deer), ("buck", deer), ("coy", coy)):
            got = set(int(k) for k in re.findall(r'OBJECT group\nname "%s_(\d+)"' % pre, text))
            self.assertEqual(got, set(range(32)), pre)
        self.assertIn('name "doe_0_coat"', deer)
        self.assertIn('name "buck_0_coat2"', deer)

    def test_vultures_real_numbers(self):
        # Stolen 2000: 0.80 turkey and 0.43 black vultures per km2 aloft; altitude classes 42/41/17 and
        # 9.4/32.6/58 percent; the probe's speed limits are the airspeeds plus 1 m/s for climb or sink.
        s = nasal("soaring.nas")
        tv = s[s.index('"tvulture": {'):s.index('"bvulture": {')]
        bv = s[s.index('"bvulture": {'):s.index("};", s.index('"bvulture": {'))]
        self.assertIn("density: 0.80", tv)
        self.assertIn("density: 0.43", bv)
        self.assertIn("alt_p: [0.42, 0.41, 0.17]", tv)
        self.assertIn("alt_p: [0.094, 0.326, 0.58]", bv)
        probe = (ADDON / "tests" / "wildlife-probe" / "addon-main.nas").read_text()
        for kind, block in (("tvulture", tv), ("bvulture", bv)):
            speed = float(re.search(r"speed: ([\d.]+)", block)[1])
            lim = float(re.search(kind + r": \[([\d.]+),", probe)[1])
            self.assertEqual(lim, speed + 1.0, kind)
        self.assertIn("var KINDS = [\"tvulture\", \"bvulture\"];", s)


if __name__ == "__main__":
    unittest.main(verbosity=2)
