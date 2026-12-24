#!/usr/bin/env python3
"""Offline tests for winds-aloft.py (bulletin decoding, times, cache, output); no network needed.

The fixtures in fixtures/ are made-up numbers laid out like the NWS FB winds aloft bulletins."""
import calendar, importlib.util, os, pathlib, sys, tempfile, time, unittest
from unittest.mock import patch

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[2]
spec = importlib.util.spec_from_file_location("winds_aloft", REPO / "launcher/sky/winds-aloft.py")
wa = importlib.util.module_from_spec(spec); spec.loader.exec_module(wa)
SAMPLE = (HERE / "fixtures/windtemp-sample.txt").read_text()
HAWAII = (HERE / "fixtures/windtemp-hawaii.txt").read_text()
NOW = calendar.timegm((2026, 12, 17, 15, 0, 0))


class Decode(unittest.TestCase):
    def test_plain(self):
        self.assertEqual(wa.decode("2410", 3000), (240, 10, None))
        self.assertEqual(wa.decode("2516+03", 6000), (250, 16, 3))
        self.assertEqual(wa.decode("2530-05", 12000), (250, 30, -5))

    def test_light_and_variable(self):
        self.assertEqual(wa.decode("9900", 3000), (0, 0, None))
        self.assertEqual(wa.decode("990031", 30000), (0, 0, -31))

    def test_over_100_kt(self):
        self.assertEqual(wa.decode("770351", 34000), (270, 103, -51))
        self.assertEqual(wa.decode("7315", 9000), (230, 115, None))

    def test_unsigned_temp_negative_above_24000(self):
        self.assertEqual(wa.decode("266444", 30000), (260, 64, -44))
        self.assertIsNone(wa.decode("266444", 18000))        # unsigned temperature only above 24,000 ft

    def test_bad(self):
        for f in ("", "24", "ABCD", "3710", "0010", "2410+3", "9800"):
            self.assertIsNone(wa.decode(f, 6000), f)


class Times(unittest.TestCase):
    def test_day_of_month_near_now(self):
        self.assertEqual(wa.day_time("171800", NOW), calendar.timegm((2026, 12, 17, 18, 0, 0)))
        jan1 = calendar.timegm((2027, 1, 1, 2, 0, 0))
        self.assertEqual(wa.day_time("311800", jan1), calendar.timegm((2026, 12, 31, 18, 0, 0)))
        self.assertEqual(wa.day_time("010000", calendar.timegm((2026, 12, 31, 22, 0, 0))),
                         calendar.timegm((2027, 1, 1, 0, 0, 0)))

    def test_use_window(self):
        v = calendar.timegm((2026, 12, 17, 18, 0, 0))
        self.assertEqual(wa.use_window(v, "1400", "2100"),
                         (calendar.timegm((2026, 12, 17, 14, 0, 0)), calendar.timegm((2026, 12, 17, 21, 0, 0))))
        v = calendar.timegm((2026, 12, 18, 0, 0, 0))                    # 24 h forecast: 1800-0600Z
        self.assertEqual(wa.use_window(v, "1800", "0600"),
                         (calendar.timegm((2026, 12, 17, 18, 0, 0)), calendar.timegm((2026, 12, 18, 6, 0, 0))))


class Parse(unittest.TestCase):
    def test_sample(self):
        (v, a, b, st), = wa.parse(SAMPLE, NOW)
        self.assertEqual(v, calendar.timegm((2026, 12, 17, 18, 0, 0)))
        self.assertEqual((b - a) // 3600, 7)
        self.assertEqual(sorted(st), ["ATL", "DEN", "MCN", "SAV"])
        self.assertEqual(st["ATL"][3000], (240, 10, None))
        self.assertEqual(st["ATL"][39000], (270, 85, -62))
        self.assertEqual(st["MCN"][3000], (0, 0, None))
        self.assertEqual(st["MCN"][34000], (270, 103, -51))

    def test_blank_low_levels(self):
        (_, _, _, st), = wa.parse(SAMPLE, NOW)
        self.assertEqual(sorted(st["DEN"]), [9000, 12000, 18000, 24000, 30000, 34000, 39000])
        self.assertEqual(st["DEN"][9000], (270, 25, -5))

    def test_garbage(self):
        self.assertEqual(wa.parse("<html>Service unavailable</html>", NOW), [])


class Output(unittest.TestCase):
    def run_main(self, cache, out, regions, net):
        net_mock = patch("urllib.request.urlopen", side_effect=net)
        with net_mock as up, patch("builtins.print") as pr, patch.object(wa.time, "time", return_value=NOW + 7200):
            rc = wa.main(["winds-aloft.py", str(cache), str(out), regions])
        self.fetches = up.call_count
        return rc, " ".join(str(a) for c in pr.call_args_list if "file" not in c.kwargs for a in c.args)

    def test_offline_cache_merged_and_written(self):
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            (d / "windtemp-all-06.txt").write_text(SAMPLE)
            (d / "windtemp-hawaii-06.txt").write_text(HAWAII)
            for f in d.iterdir():
                os.utime(f, (NOW, NOW))                               # stale: fetch tried and fails
            rc, printed = self.run_main(d, d / "out.txt", "all,hawaii", OSError("offline"))
            self.assertEqual(rc, 0)
            rows = (d / "out.txt").read_text().splitlines()
            b = [r for r in rows if r.startswith("B|")]
            self.assertEqual(len(b), 1)
            self.assertEqual(b[0], "B|0|%d|%d|%d" % (calendar.timegm((2026, 12, 17, 18, 0, 0)),
                                                     calendar.timegm((2026, 12, 17, 14, 0, 0)),
                                                     calendar.timegm((2026, 12, 17, 21, 0, 0))))
            s = {r.split("|")[2]: r.split("|")[3] for r in rows if r.startswith("S|")}
            self.assertEqual(sorted(s), ["ATL", "DEN", "HNL", "ITO", "LIH", "MCN", "OGG", "SAV"])
            self.assertTrue(s["MCN"].startswith("3000/0/0/;6000/260/12/5;"))
            self.assertIn("34000/270/103/-51", s["MCN"])
            self.assertIn("mga-winds/file=", printed)
            self.assertIn("station-count=8", printed)
            self.assertEqual(self.fetches, 12)                      # 2 regions x 3 forecasts x 2 API paths tried

    def test_site_path_when_data_path_fails(self):
        class Resp:
            def __init__(self, b): self.b = b
            def read(self, n): return self.b
            def __enter__(self): return self
            def __exit__(self, *a): return False
        seen = []
        def net(req, timeout=0):
            seen.append(req.full_url)
            if "/api/data/" in req.full_url:
                raise OSError("404")
            return Resp(SAMPLE.encode())
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            rc, printed = self.run_main(d, d / "out.txt", "all", net)
            self.assertIn("station-count=", printed)
            self.assertTrue(any("/api/site/windtemp" in u for u in seen))
            self.assertTrue((d / "windtemp-all-06.txt").is_file())

    def test_nothing(self):
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            rc, printed = self.run_main(d / "c", d / "out.txt", "all", OSError("offline"))
            self.assertEqual((rc, printed), (0, ""))
            self.assertFalse((d / "out.txt").exists())

    def test_bad_download_keeps_old_cache(self):
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            p = d / "windtemp-all-06.txt"
            p.write_text(SAMPLE)
            os.utime(p, (NOW, NOW))

            class R:
                def __enter__(self): return self
                def __exit__(self, *a): return False
                def read(self, n): return b"<html>busy</html>"
            rc, printed = self.run_main(d, d / "out.txt", "all", lambda *a, **k: R())
            self.assertEqual(p.read_text(), SAMPLE)
            self.assertEqual(self.fetches, 6)                       # 06, 12 and 24 h, each on both API paths
            self.assertIn("station-count=4", printed)

    def test_bad_region_names_never_reach_a_path_or_url(self):
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            rc, printed = self.run_main(d / "c", d / "out.txt", "../x,a/b,ALL&x=1", AssertionError("no fetch"))
            self.assertEqual((rc, printed), (0, ""))
            self.assertEqual(self.fetches, 0)
            self.assertEqual(sorted(x.name for x in d.rglob("*")), ["c"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
