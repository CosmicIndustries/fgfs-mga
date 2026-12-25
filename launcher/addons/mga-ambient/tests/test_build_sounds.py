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

    def test_spectrogram_passes_over_a_voice(self):
        """A narrow, harmonic burst (a voice-like hum) that barely moves the overall level is found by the
        spectrogram and the stretch holding it passed over; birdsong in the song band does not count."""
        x = noise(60)
        t = np.arange(len(x)) / R
        voice = sum(np.sin(2 * np.pi * h * 330 * t) for h in (1, 2, 3))      # a voice's low harmonics
        gate = np.zeros(len(x))
        bl = int(0.4 * R)
        for c in list(np.arange(1.0, 38.0, 3.0)) + [55.0, 58.0]:      # bursts everywhere but 40-53 s
            gate[int(c * R):int(c * R) + bl] = np.hanning(bl)          # soft onsets, like a voice or a bird
        y = x + voice * gate * 1.2 * float(np.sqrt(np.mean(x ** 2)))
        lev = b.frame_db(b.a_weighted(y), int(0.25 * R)); clean = b.frame_db(b.a_weighted(x), int(0.25 * R))
        self.assertLess(float(np.max(lev - clean)), 6.0)              # under the level pass's bang limit
        spec = b.band_levels(y)
        f = int(round(1 / b.SPEC_HOP_S))
        self.assertGreater(b.intruder_db(spec[1 * f:13 * f], "bed"), b.SPEC_LIMIT_DB)
        self.assertLess(b.intruder_db(spec[40 * f:52 * f], "bed"), b.SPEC_LIMIT_DB)
        st = b.choose(y, "bed", 11.75, 4)                             # only one stretch is free of the voice
        self.assertEqual(len(st), 1, st)
        self.assertTrue(38.4 <= st[0] and st[0] + 11.75 <= 55.0, st)
        self.assertGreater(b.choose.passed_over, 0)
        self.assertGreater(len(b.choose(y, "bed", 11.75, 4, spectral=False)), 1)   # the level pass alone takes them
        # the same burst high up, in the song band, is a bird to the song layers
        chirp = np.sin(2 * np.pi * 4200 * t) * gate * 0.3 * float(np.sqrt(np.mean(x ** 2)))
        spec2 = b.band_levels(x + chirp)
        self.assertLess(b.intruder_db(spec2[1 * f:13 * f], "song"), b.SPEC_LIMIT_DB)
        # frogs: their own calls (here the voice-like bursts) are the sound; own_hz leaves them alone
        self.assertLess(b.intruder_db(spec[1 * f:13 * f], "bed", own_hz=(300, 5000)), b.SPEC_LIMIT_DB)
        self.assertEqual(len(b.choose(y, "bed", 11.75, 4, own_hz=(300, 5000))), 4)

    def test_events_whole_and_centred(self):
        """Event clips hold one burst (a bark bout) well inside them, quiet at both ends, the loudest second
        levelled to the engine loop."""
        x = noise(90, level=-50)
        t = np.arange(len(x)) / R
        bark = sum(np.sin(2 * np.pi * h * 600 * t) for h in (1, 2, 3)) * 0.05
        gate = np.zeros(len(x))
        bl = int(0.6 * R)
        for c in (12.0, 33.0, 61.0):
            gate[int(c * R):int(c * R) + bl] = np.hanning(bl)
        y = x + bark * gate
        st = b.choose_events(y, 5.75, 6, (400, 3000))
        self.assertEqual(len(st), 3, st)                                 # three bursts, three clips, no empty ones
        for s0 in st:
            c = min((12.0, 33.0, 61.0), key=lambda c: abs(c - s0))
            self.assertTrue(s0 + 0.5 <= c and c + 0.6 <= s0 + 5.75 - 0.5, (s0, c))   # whole and away from the ends
        clip = b.make_event_clip(y, st[0], 6)
        self.assertAlmostEqual(max(b.frame_db(b.a_weighted(clip), R)), b.TARGET_DBA_FS, delta=0.3)
        self.assertLess(abs(clip[0]) + abs(clip[-1]), 1e-3)
        self.assertEqual(b.speeds_for("event", 3), [1.0] * 3)          # real pitch

    def test_events_pass_over_clinks(self):
        """A burst with a sharp clink in it (a collar tag, a glass) is not used; clean bursts are."""
        x = noise(90, level=-50)
        t = np.arange(len(x)) / R
        bark = sum(np.sin(2 * np.pi * h * 600 * t) for h in (1, 2, 3)) * 0.05
        gate = np.zeros(len(x)); bl = int(0.6 * R)
        for c in (12.0, 33.0, 61.0):
            gate[int(c * R):int(c * R) + bl] = np.hanning(bl)
        y = x + bark * gate
        k = int(0.02 * R)                                                # a 20 ms clink at 4 kHz by the second bark
        clink = np.sin(2 * np.pi * 4000 * np.arange(k) / R) * np.exp(-np.arange(k) / (0.004 * R)) * 0.6
        y[int(34.0 * R):int(34.0 * R) + k] += clink
        st = b.choose_events(y, 5.75, 6, (400, 3000))
        self.assertEqual(len(st), 2, st)
        for s0 in st:
            self.assertFalse(s0 <= 34.0 <= s0 + 5.75, "the clinking window was used (%.2f)" % s0)

    def test_sharp_chips_turned_down_not_cut(self):
        """A sharp chip standing far over the song around it is turned down by several dB, still there;
        the song itself is left as it is."""
        rng = np.random.default_rng(3)
        n = 6 * R
        t = np.arange(n) / R
        song = np.sin(2 * np.pi * (3000 + 500 * np.sin(2 * np.pi * 6 * t)) * t) * 0.02     # sustained warble
        x = song + rng.normal(0, 1e-4, n)
        k = int(0.015 * R)
        chip = np.sin(2 * np.pi * 6000 * np.arange(k) / R) * np.hanning(k) * 0.4          # ~20 dB over the song
        at = 3 * R
        x[at:at + k] += chip
        y = b.soften_transients(x)
        self.assertEqual(len(y), n)
        drop = b.rms_db(x[at:at + k]) - b.rms_db(y[at:at + k])
        self.assertGreater(drop, 4, "chip turned down by %.1f dB" % drop)
        self.assertLessEqual(drop, b.SOFTEN_MAX_DB + 0.5)
        self.assertGreater(b.rms_db(y[at:at + k]) - b.rms_db(song[at:at + k]), 3, "chip still heard")
        calm = slice(R, 2 * R)
        self.assertLess(abs(b.rms_db(x[calm]) - b.rms_db(y[calm])), 0.3, "song untouched")

    def test_hiss_under_birdsong_gated_down(self):
        rng = np.random.default_rng(7)
        r = b.RATE
        hiss = rng.normal(0, 10 ** (-45 / 20), 40 * r)                 # steady broadband hiss
        t = np.arange(int(0.15 * r)) / r
        call = np.sin(2 * np.pi * (3000 + 4000 * t) * t) * np.hanning(len(t)) * 10 ** (-20 / 20)
        song = np.zeros(40 * r)
        for k in range(0, 40 * r - len(t), int(0.7 * r)):               # a chirp every 0.7 s
            song[k:k + len(t)] += call
        x = hiss + song
        floor = b.noise_floor(x)
        out = b.denoise(x[:10 * r], floor)
        self.assertEqual(len(out), 10 * r)
        gaps = np.ones(10 * r, bool)                                      # samples away from every chirp
        for k in range(0, 10 * r, int(0.7 * r)):
            gaps[max(0, k - int(0.03 * r)):k + len(t) + int(0.03 * r)] = False
        hiss_cut = b.rms_db(x[:10 * r][gaps]) - b.rms_db(out[gaps])
        self.assertGreater(hiss_cut, 10, "hiss between calls down by %.1f dB" % hiss_cut)
        self.assertLessEqual(hiss_cut, b.DENOISE_MAX_DB + 1, "some air left (%.1f dB)" % hiss_cut)
        calls = ~gaps
        kept = b.rms_db(out[calls]) - b.rms_db(x[:10 * r][calls])
        self.assertGreater(kept, -2.0, "calls kept within 2 dB (%.1f dB)" % kept)

    def test_nothing_downloaded_twice(self):
        src = {"layers": {"rain": {"ids": [1, 2, 3]}, "wind": {"ids": [4]}}}
        with tempfile.TemporaryDirectory() as d:
            for i in (1, 4):
                open(os.path.join(d, "%d.mp3" % i), "wb").write(b"x")
            idx = [{"id": 1, "status": "ok"}, {"id": 2, "status": "rejected: licence by-nc"},
                   {"id": 3, "status": "failed: timed out"}, {"id": 4, "status": "ok"}]
            json.dump(idx, open(os.path.join(d, "index.json"), "w"))
            self.assertEqual(b.to_download(src, d), [("rain", 3)])        # only the failed one is tried again
            self.assertEqual(b.to_download(src, d, first_only=True), [])   # both layers already have one
            calls = []
            def get(url):
                calls.append(url)
                raise OSError("offline")
            b.fetch(src, d, get=get, pause=0)
            self.assertEqual(calls, ["https://freesound.org/s/3/"], "downloaded or turned-down ones not fetched again")
            idx3 = b.load_index(d)[3]
            self.assertEqual(idx3["tries"], 2)                           # its second failed try
            b.fetch(src, d, get=get, pause=0)                              # third try
            self.assertEqual(b.load_index(d)[3]["tries"], 3)
            self.assertEqual(b.to_download(src, d), [], "given up after three failed Updates")
            os.remove(os.path.join(d, "4.mp3"))
            self.assertEqual(b.to_download(src, d, first_only=True), [("wind", 4)])

    def test_wind_on_the_microphone(self):
        """Gusty low rumble (wind hitting the mic) is cut by the layer's low cut and its stretches passed over;
        layers without a low cut (rain) choose as before."""
        x = noise(90, lo=1000, hi=6000)                                  # a leafy rustle
        rum = b.band(rng.standard_normal(len(x)), 30, 200)
        env = np.ones(len(x))
        g = 10 ** (rng.standard_normal(int(90 / 0.25)) * 8 / 20)          # gusts: 8 dB swings every 0.25 s
        env = np.repeat(g, int(0.25 * R))[:len(x)]
        env[int(40 * R):int(55 * R)] = 0.02                               # a calm stretch, 40-55 s
        y = x + rum * env * 3 * float(np.sqrt(np.mean(x ** 2)) / np.sqrt(np.mean(rum ** 2)))
        st = b.choose(b.low_cut(y, 150), "bed", 11.75, 1, raw=y, buffet=True)
        self.assertTrue(40 <= st[0] and st[0] + 11.75 <= 55, st)
        cut = b.low_cut(y, 150)
        f = np.fft.rfftfreq(len(cut), 1 / R)
        spec = np.abs(np.fft.rfft(cut)) ** 2
        self.assertLess(spec[f < 140].sum() / spec.sum(), 1e-6)       # nothing left under the cut
        self.assertIs(b.low_cut(y, 30), y)
        self.assertEqual(b.choose(x, "bed", 11.75, 2), b.choose(x, "bed", 11.75, 2, raw=x, buffet=False))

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

    def test_speed_shifts_pitch_slightly(self):
        """A 1000 Hz tone cut at +1.2 % speed comes out at 1012 Hz, same length, same level."""
        x = np.sin(2 * np.pi * 1000 * np.arange(int(30 * R)) / R) * 0.1
        c0, c1 = b.make_clip(x, 1.0, 12), b.make_clip(x, 1.0, 12, speed=1.012)
        self.assertEqual(len(c0), len(c1))
        f = np.fft.rfftfreq(len(c1), 1 / R)
        self.assertAlmostEqual(f[np.argmax(np.abs(np.fft.rfft(c0)))], 1000, delta=1)
        self.assertAlmostEqual(f[np.argmax(np.abs(np.fft.rfft(c1)))], 1012, delta=1)
        self.assertAlmostEqual(b.rms_db(b.a_weighted(c0)), b.rms_db(b.a_weighted(c1)), delta=0.2)

    def test_speeds_for(self):
        self.assertEqual(b.speeds_for("song", 4), [1.0] * 4)          # birds keep their real pitch
        v = b.speeds_for("bed", 6)
        self.assertEqual(len(set(v)), 6)
        self.assertLess(max(abs(s - 1) for s in v), 0.02)              # under 2 %: not heard as a change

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
            os.remove(os.path.join(dl, "index.json"))                 # a stopped run left the files, not the index
            n = len(calls)
            b.fetch(src, dl, get=get, pause=0)
            self.assertFalse(any(u.endswith(".mp3") for u in calls[n:]))  # pages read again, audio kept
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


    def test_one_per_layer_first_then_extra_clips(self):
        src = {"layers": {"wind": {"kind": "bed", "length_s": 12, "variants": 4, "ids": [41, 42]}}}
        pages = {41: page(["http://creativecommons.org/publicdomain/zero/1.0/"], sid=41, title="Wind A"),
                 42: page(["http://creativecommons.org/licenses/by/4.0/"], sid=42, title="Wind B")}
        calls = []

        def get(url):
            calls.append(url)
            if url.endswith(".mp3"):
                return url, b"ID3fake"
            sid = int(url.rstrip("/").split("/")[-1])
            return "https://freesound.org/people/someone/sounds/%d/" % sid, pages[sid].encode()

        with tempfile.TemporaryDirectory() as d:
            dl, out = os.path.join(d, "dl"), os.path.join(d, "out")
            idx = b.fetch(src, dl, get=get, pause=0, first_only=True)
            self.assertEqual([r["id"] for r in idx], [41])              # the backup waits
            self.assertEqual(b.cut(src, dl, out, decoder=lambda p: noise(120))["wind"],
                             ["wind-1.wav", "wind-2.wav", "wind-3.wav", "wind-4.wav"])
            idx = b.fetch(src, dl, get=get, pause=0)
            self.assertEqual([r["id"] for r in idx], [41, 42]); self.assertEqual(b.fetch.new, 1)
            self.assertEqual(sum(u.endswith(".mp3") for u in calls), 2)  # 41 was not downloaded twice
            made = b.cut(src, dl, out, decoder=lambda p: noise(120))
            self.assertEqual(len(made["wind"]), 4)
            cr = open(os.path.join(out, "CREDITS.md")).read()
            self.assertIn("Wind A", cr); self.assertIn("Wind B", cr)    # clips from both, both credited
            self.assertIn("speed", cr)

if __name__ == "__main__":
    unittest.main()
