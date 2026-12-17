#!/usr/bin/env python3
"""Offline tests for satellites.py (TLE checks, parsing, cache, output); no network needed."""
import importlib.util, math, pathlib, sys, tempfile, unittest
from unittest.mock import patch

REPO = pathlib.Path(__file__).resolve().parents[3]
spec = importlib.util.spec_from_file_location("satellites", REPO / "launcher/sky/satellites.py")
sat = importlib.util.module_from_spec(spec); spec.loader.exec_module(sat)

# ISS example from Wikipedia's "Two-line element set" article
ISS = ("ISS (ZARYA)\n1 25544U 98067A   08264.51782528 -.00002182  00000-0 -11606-4 0  2927\n"
       "2 25544  51.6416 247.4627 0006703 130.5360 325.0288 15.72125391563537\n")
# Molniya 2-14 from the SGP4 verification set: 12-hour orbit, deep space
MOLNIYA = ("MOLNIYA 2-14\n1 08195U 75081A   06176.33215444  .00000099  00000-0  11873-3 0   813\n"
           "2 08195  64.1586 279.0717 6877146 264.7651  20.2257  2.00491383225656\n")


class Parse(unittest.TestCase):
    def test_checksum(self):
        l1, l2 = ISS.splitlines()[1:]
        self.assertTrue(sat.checksum_ok(l1) and sat.checksum_ok(l2))
        self.assertFalse(sat.checksum_ok(l1[:68] + "0"))

    def test_fields(self):
        (norad, r), = list(sat.parse(ISS, "stations"))
        self.assertEqual(norad, 25544)
        self.assertAlmostEqual(r["epoch"], 2454730.01782528, places=8)   # 2008 day 264.51782528
        self.assertAlmostEqual(r["bstar"], -0.11606e-4, places=12)
        self.assertAlmostEqual(r["ecc"], 0.0006703)
        self.assertAlmostEqual(math.degrees(r["incl"]), 51.6416)
        self.assertAlmostEqual(r["n"] * 1440 / (2 * math.pi), 15.72125391)
        self.assertEqual(r["mag"], -1.3)

    def test_exponent_fields(self):
        self.assertEqual(sat.tle_float(" 00000-0"), 0.0)
        self.assertAlmostEqual(sat.tle_float(" 11873-3"), 0.11873e-3)
        self.assertAlmostEqual(sat.tle_float("-30915-6"), -0.30915e-6)

    def test_bad_entry_skipped(self):
        bad = ISS.replace("2927", "2928")
        self.assertEqual(list(sat.parse(bad + MOLNIYA, "visual"))[0][0], 8195)

    def test_group_magnitude(self):
        txt = ISS.replace("25544", "44235")
        lines = txt.splitlines()
        # re-checksum the edited lines
        fix = lambda l: l[:68] + str(sum(int(c) if c.isdigit() else (1 if c == "-" else 0) for c in l[:68]) % 10)
        txt = "\n".join([lines[0], fix(lines[1]), fix(lines[2])])
        (_, r), = list(sat.parse(txt, "starlink"))
        self.assertEqual(r["mag"], 6.5)


class Output(unittest.TestCase):
    def run_main(self, cache, out, groups, net):
        with patch("urllib.request.urlopen", side_effect=net), patch("builtins.print") as pr:
            rc = sat.main(["satellites.py", str(cache), str(out), groups])
        return rc, " ".join(str(a) for c in pr.call_args_list if "file" not in c.kwargs for a in c.args)

    def test_offline_with_cache_and_deep_space_left_out(self):
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            (d / "tle-visual.txt").write_text(ISS + MOLNIYA)
            import os, time
            old = time.time() - 30 * 86400
            os.utime(d / "tle-visual.txt", (old, old))          # stale: a fetch is tried and fails
            rc, printed = self.run_main(d, d / "out.txt", "visual", OSError("offline"))
            self.assertEqual(rc, 0)
            rows = (d / "out.txt").read_text().splitlines()
            self.assertEqual(len(rows), 1)
            self.assertTrue(rows[0].startswith("25544|ISS (ZARYA)|"))
            self.assertEqual(len(rows[0].split("|")), 11)
            self.assertIn("count=1", printed)
            self.assertIn("deep-space-left-out=1", printed)

    def test_nothing_at_all(self):
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            rc, printed = self.run_main(d, d / "out.txt", "visual", OSError("offline"))
            self.assertEqual(rc, 0)
            self.assertEqual(printed, "")
            self.assertFalse((d / "out.txt").exists())

    def test_bad_download_keeps_old_cache(self):
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            (d / "tle-visual.txt").write_text(ISS)
            import os, time
            old = time.time() - 30 * 86400
            os.utime(d / "tle-visual.txt", (old, old))

            class R:
                def __enter__(self): return self
                def __exit__(self, *a): return False
                def read(self, n=-1): return b"<html>rate limited</html>"
            rc, printed = self.run_main(d, d / "out.txt", "visual", lambda *a, **k: R())
            self.assertEqual((d / "tle-visual.txt").read_text(), ISS)
            self.assertIn("count=1", printed)


class GroupNames(unittest.TestCase):
    def test_bad_group_names_never_reach_a_path_or_url(self):
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            with patch("urllib.request.urlopen", side_effect=AssertionError("no fetch")) as up, \
                 patch("builtins.print"):
                rc = sat.main(["satellites.py", str(d / "c"), str(d / "out.txt"), "../../x,a/b,VISUAL&x=1,"])
            self.assertEqual(rc, 0)
            up.assert_not_called()
            self.assertEqual(sorted(x.name for x in d.rglob("*")), ["c"])

    def test_good_group_names(self):
        for g in ("visual", "stations", "starlink", "gps-ops", "last-30-days"):
            self.assertTrue(sat.group_ok(g), g)
        for g in ("", "..", "a/b", "a.b", "Visual", "x" * 40, "a&b"):
            self.assertFalse(sat.group_ok(g), g)


if __name__ == "__main__":
    unittest.main(verbosity=2)
