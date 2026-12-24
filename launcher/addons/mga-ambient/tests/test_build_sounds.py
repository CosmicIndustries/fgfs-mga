#!/usr/bin/env python3
"""Tests for tools/build_sounds.py with made-up audio and pages (no network): python3 -m unittest discover."""
import json, os, sys, tempfile, unittest, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "../../../.."))
sys.path.insert(0, os.path.join(HERE, "..", "tools"))
import build_sounds as b

R = b.RATE
rng = np.random.default_rng(20261224)


def noise(seconds, lo=300, hi=6000, level=-30.0):
    x = b.band(rng.standard_normal(int(seconds * R)), lo, hi)
    return x * 10 ** ((level - b.rms_db(x)) / 20)


def page(licence_links, sid=167034, user=2328971, title="Light Rain"):
    links = "".join('<a href="%s">licence</a>' % l for l in licence_links)
    return ('<html><head><meta property="og:title" content="%s" /></head><body>%s'
            '<div data-mp3="https://cdn.freesound.org/previews/%d/%d_%d-hq.mp3"></div></body></html>'
            % (title, links, sid // 1000, sid, user))


class Weighting(unittest.TestCase):
    def test_a_weighting_points(self):
        self.assertAlmostEqual(b.a_weight_db([1000])[0], 0.0, delta=0.05)
        self.assertAlmostEqual(b.a_weight_db([100])[0], -19.1, delta=0.1)
        self.assertAlmostEqual(b.a_weight_db([4000])[0], 1.0, delta=0.1)

    def test_target_is_the_engine_cruise_loop(self):
        with wave.open(os.path.join(REPO, "aircraft/real-sounds/Sounds/piston-cruise.wav")) as w:
            rate = w.getframerate()
            x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2") / 32768.0
        self.assertAlmostEqual(b.rms_db(b.a_weighted(x, rate)), b.TARGET_DBA_FS, delta=0.2)


class Licence(unittest.TestCase):
    def test_cc0_and_by_kept(self):
        r = b.describe(167034, "https://freesound.org/people/soundrecorder7/sounds/167034/",
                       page(["http://creativecommons.org/publicdomain/zero/1.0/"]))
        self.assertEqual(r["status"], "ok"); self.assertEqual(r["licence"], "CC0 1.0")
        self.assertEqual(r["author"], "soundrecorder7"); self.assertEqual(r["title"], "Light Rain")
        self.assertTrue(r["preview"].endswith("/167/167034_2328971-hq.mp3"))
        r = b.describe(167034, "x", page(["https://creativecommons.org/licenses/by/4.0/"]))
        self.assertEqual(r["licence"], "CC BY 4.0")

    def test_others_rejected(self):
        for l in ("http://creativecommons.org/licenses/by-nc/4.0/", "http://creativecommons.org/licenses/by-sa/4.0/",
                  "http://creativecommons.org/licenses/sampling+/1.0/", "http://creativecommons.org/licenses/by-nd/3.0/"):
            self.assertTrue(b.describe(1, "x", page([l], sid=1)).get("status", "").startswith("rejected"), l)
        two = page(["http://creativecommons.org/licenses/by/4.0/", "http://creativecommons.org/publicdomain/zero/1.0/"])
        self.assertTrue(b.describe(167034, "x", two)["status"].startswith("rejected"))
        self.assertTrue(b.describe(167034, "x", "<html></html>")["status"].startswith("rejected"))

    def test_preview_must_be_this_sound(self):
        p = page(["http://creativecommons.org/publicdomain/zero/1.0/"], sid=999999)
        self.assertEqual(b.describe(167034, "x", p)["status"], "rejected: no preview on the page")


class Choosing(unittest.TestCase):
    def test_bed_avoids_a_bang(self):
        x = noise(40)
        x[int(5 * R):int(5.3 * R)] += noise(0.3, 100, 8000, -5)      # a door slam at 5 s
        x[int(27 * R):int(27.2 * R)] += noise(0.2, 100, 8000, -5)    # another at 27 s
        starts = b.choose(x, "bed", 11.75, 2)
        self.assertEqual(len(starts), 2)
        for s in starts:
            self.assertFalse(s <= 5.3 and s + 11.75 >= 5, starts)
            self.assertFalse(s <= 27.2 and s + 11.75 >= 27, starts)
        self.assertGreaterEqual(abs(starts[0] - starts[1]), 11.75)

    def test_song_takes_the_busy_part(self):
        x = noise(60, 100, 800, -30)                                  # traffic-like hum all through
        t = np.arange(int(20 * R)) / R
        chirps = np.sin(2 * np.pi * (3000 + 800 * np.sin(2 * np.pi * 3 * t)) * t) * (np.sin(2 * np.pi * 1.5 * t) > 0.3)
        x[int(30 * R):int(50 * R)] += 0.05 * chirps                    # birds from 30 to 50 s
        s = b.choose(x, "song", 19.75, 1)[0]
        self.assertTrue(29 <= s <= 31, s)

    def test_too_short(self):
        with self.assertRaises(ValueError):
            b.choose(noise(5), "bed", 11.75, 1)


class Clips(unittest.TestCase):
    def test_level_fade_and_length(self):
        x = noise(30)
        c = b.make_clip(x, 2.0, 12)
        self.assertEqual(len(c), int(round(11.75 * R)))
        self.assertLess(abs(c[0]) + abs(c[-1]), 1e-3)                # faded to nothing at both ends
        # the sine fade halves the power, so a clip alone is 3 dB under the target
        self.assertAlmostEqual(b.rms_db(b.a_weighted(c)), b.TARGET_DBA_FS - 3.0, delta=0.3)

    def test_two_queues_sum_steady(self):
        """Clips started every L/2 alternately (as the add-on does) give a steady level, within 1 dB."""
        L = 12.0
        x = noise(120)
        clips = [b.make_clip(x, s, L) for s in (0, 13, 26, 39, 52, 65, 78)]
        out = np.zeros(int(60 * R))
        for k in range(10):                                           # starts at 0, 6, 12, ... s
            c = clips[k % len(clips)]
            i = int(round(k * L / 2 * R)) + int(rng.integers(0, int(0.05 * R)))   # up to 50 ms late (a frame)
            out[i:i + len(c)] += c[:max(0, len(out) - i)]
        steady = out[int(6.5 * R):int(48 * R)]                         # after the first half-clip fade-in
        lev = b.frame_db(b.a_weighted(steady), int(1.0 * R))
        self.assertLess(float(np.max(np.abs(lev - b.TARGET_DBA_FS))), 1.0, lev)


class EndToEnd(unittest.TestCase):
    def test_fetch_then_cut(self):
        src = {"layers": {"rain": {"kind": "bed", "length_s": 12, "variants": 2, "ids": [11, 12]},
                          "birds-song": {"kind": "song", "length_s": 20, "variants": 1, "ids": [21]},
                          "frogs": {"kind": "bed", "length_s": 16, "variants": 2, "ids": [31]}}}
        pages = {11: page(["http://creativecommons.org/licenses/by-nc/4.0/"], sid=11),
                 12: page(["http://creativecommons.org/publicdomain/zero/1.0/"], sid=12, title="Rain"),
                 21: page(["http://creativecommons.org/licenses/by/4.0/"], sid=21, title="Wren")}
        calls = []

        def get(url):
            calls.append(url)
            if url.endswith(".mp3"):
                return url, b"ID3fake"
            sid = int(url.rstrip("/").split("/")[-1])
            if sid not in pages:
                raise OSError("404")
            return "https://freesound.org/people/someone/sounds/%d/" % sid, pages[sid].encode()

        with tempfile.TemporaryDirectory() as d:
            dl, out = os.path.join(d, "dl"), os.path.join(d, "out")
            idx = b.fetch(src, dl, get=get, pause=0)
            st = {r["id"]: r["status"] for r in idx}
            self.assertTrue(st[11].startswith("rejected")); self.assertEqual(st[12], "ok")
            self.assertEqual(st[21], "ok"); self.assertTrue(st[31].startswith("failed"))
            n = len(calls)
            b.fetch(src, dl, get=get, pause=0)                           # second run: kept files not fetched again
            self.assertFalse(any(u.endswith(".mp3") for u in calls[n:]))
            made = b.cut(src, dl, out, decoder=lambda p: noise(60))
            self.assertEqual(sorted(made), ["birds-song", "rain"])
            self.assertEqual(made["rain"], ["rain-1.wav", "rain-2.wav"])
            xml = open(os.path.join(out, "clips.xml")).read()
            self.assertIn("<name>rain</name>", xml); self.assertNotIn("frogs", xml)
            cr = open(os.path.join(out, "CREDITS.md")).read()
            self.assertIn("CC0 1.0", cr); self.assertIn("CC BY 4.0", cr); self.assertIn("someone", cr)
            sp = os.path.join(d, "sources.json")
            with open(sp, "w") as f:
                json.dump(src, f)
            self.assertEqual(b.main(["x", "uptodate", sp, out]), 1)       # not made by main yet
            real = b.decode
            b.decode = lambda p: noise(60)
            try:
                self.assertEqual(b.main(["x", "cut", sp, dl, out]), 0)
            finally:
                b.decode = real
            self.assertEqual(b.main(["x", "uptodate", sp, out]), 0)
            with open(sp, "a") as f:
                f.write(" ")
            self.assertEqual(b.main(["x", "uptodate", sp, out]), 1)       # list changed: make again
            with wave.open(os.path.join(out, "rain-1.wav")) as w:
                self.assertEqual((w.getnchannels(), w.getframerate(), w.getsampwidth()), (1, b.RATE, 2))
                self.assertAlmostEqual(w.getnframes() / b.RATE, 11.75, delta=0.01)


if __name__ == "__main__":
    unittest.main()
