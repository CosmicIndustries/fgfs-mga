#!/usr/bin/env python3
"""Regression tests for real-sound loop cutting and minimum-size WAV preparation."""
import os
import sys
import tempfile
import unittest
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, os.path.join(ROOT, "aircraft", "real-sounds", "src"))
import make_loops
import gen_sounds
import make_horn


class AudioToolTests(unittest.TestCase):
    def test_short_one_shot_gets_bounded_fades(self):
        samples = np.sin(2 * np.pi * 300 * np.arange(2205) / make_loops.RATE)
        result = make_loops.make_once(samples, 0.0, 0.05)
        self.assertEqual(result.size, 2205)
        self.assertTrue(np.isfinite(result).all())
        self.assertAlmostEqual(float(result[0]), 0.0, places=8)
        self.assertAlmostEqual(float(result[-1]), 0.0, places=8)

    def test_one_shot_rejects_segment_beyond_recording(self):
        with self.assertRaisesRegex(ValueError, "too short"):
            make_loops.make_once(np.ones(100), 0.0, 1.0)

    def test_loop_requires_room_for_crossfade(self):
        with self.assertRaisesRegex(ValueError, "exceed the"):
            make_loops.make_loop(np.ones(make_loops.RATE), 0.0, 0.2)

    def test_loop_returns_requested_length(self):
        n = int(1.0 * make_loops.RATE)
        samples = np.sin(2 * np.pi * 180 * np.arange(n) / make_loops.RATE)
        result = make_loops.make_loop(samples, 0.0, 0.5)
        self.assertEqual(result.size, int(0.5 * make_loops.RATE))
        self.assertTrue(np.isfinite(result).all())

    def test_profile_reports_an_exact_half_second_recording(self):
        import contextlib
        import io
        samples = np.sin(2 * np.pi * 200 * np.arange(int(0.5 * make_loops.RATE)) / make_loops.RATE)
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            make_loops.profile(samples)
        self.assertIn("0.0 s", output.getvalue())

    def test_wav_writer_rejects_empty_audio(self):
        with tempfile.TemporaryDirectory() as td:
            with self.assertRaisesRegex(ValueError, "non-empty finite"):
                make_loops.write(os.path.join(td, "empty.wav"), np.array([]))

    def test_lengthener_rejects_empty_source_wav(self):
        with tempfile.TemporaryDirectory() as td:
            acroot = os.path.join(td, "Aircraft")
            src = os.path.join(acroot, "Plane", "Sounds", "real", "empty.wav")
            os.makedirs(os.path.dirname(src))
            with wave.open(src, "wb") as w:
                w.setnchannels(1); w.setsampwidth(2); w.setframerate(44100)
            xml = '<PropertyList><fx><engine><mode>looped</mode><path>Aircraft/Plane/Sounds/real/empty.wav</path></engine></fx></PropertyList>'
            with self.assertRaisesRegex(ValueError, "empty WAV"):
                gen_sounds.lengthen_short(xml, acroot, td, "Plane")

    def test_lengthener_creates_valid_copy_for_short_nonempty_wav(self):
        with tempfile.TemporaryDirectory() as td:
            acroot = os.path.join(td, "Aircraft")
            src = os.path.join(acroot, "Plane", "Sounds", "real", "short.wav")
            os.makedirs(os.path.dirname(src))
            with wave.open(src, "wb") as w:
                w.setnchannels(1); w.setsampwidth(2); w.setframerate(44100)
                w.writeframes(np.arange(100, dtype="<i2").tobytes())
            xml = '<PropertyList><fx><engine><mode>looped</mode><path>Aircraft/Plane/Sounds/real/short.wav</path></engine></fx></PropertyList>'
            text, fixed = gen_sounds.lengthen_short(xml, acroot, td, "Plane")
            self.assertEqual(len(fixed), 1)
            self.assertIn("aax/", text)
            import xml.etree.ElementTree as ET
            root = ET.fromstring(text)
            copy_ref = root.find("./fx/engine/path").text
            self.assertTrue(copy_ref.startswith("Aircraft/Plane/"))
            copy_path = os.path.join(acroot, copy_ref[len("Aircraft/"):])
            self.assertGreaterEqual(os.path.getsize(copy_path), gen_sounds.MIN_DATA_BYTES)
            with wave.open(copy_path, "rb") as w:
                self.assertGreater(w.getnframes(), 0)


class GearHornTests(unittest.TestCase):
    SOUNDS = os.path.join(ROOT, "aircraft", "real-sounds", "Sounds")

    def test_horn_beeps_90_times_a_minute_and_loops_cleanly(self):
        x = make_horn.horn()
        self.assertEqual(x.size, int(round(make_loops.RATE * 60 / 90)))
        loop = np.tile(x, 90)                       # one minute of the looped file
        blocks = np.abs(loop[: loop.size // 147 * 147]).reshape(-1, 147).max(axis=1)   # 3.3 ms envelope
        env = blocks > 0.01
        onsets = np.count_nonzero(env[1:] & ~env[:-1]) + int(env[0])
        self.assertEqual(onsets, 90)
        self.assertLess(abs(x[0]), 1e-3)            # no click at the loop point
        self.assertLess(abs(x[-1]), 1e-3)

    def test_committed_horn_wav_matches_generator(self):
        with wave.open(os.path.join(self.SOUNDS, "gear-horn.wav")) as w:
            self.assertEqual((w.getnchannels(), w.getsampwidth(), w.getframerate()), (1, 2, 44100))
            data = np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32767.0
        ref = make_horn.horn()
        ref = ref * min(1.0, 0.98 / np.max(np.abs(ref)))
        self.assertEqual(data.size, ref.size)
        self.assertLess(np.max(np.abs(data - ref)), 1e-3)
        self.assertGreaterEqual(data.size * 2, gen_sounds.MIN_DATA_BYTES)   # AeonWave can load it

    def test_stock_pa28_wind_and_avionics_fan_tidied(self):
        # FlightGear's own PA28 sound.xml (FGAddon trunk, fetched Dec 24 2026): wind had a floor that played at
        # 0 kt, and the avionics fan played at up to 0.1 inside and outside the plane
        import xml.etree.ElementTree as ET
        base = os.path.join(HERE, "fixtures", "pa28-stock-sound.xml")
        stock = ET.parse(base).getroot()
        self.assertGreater(float(stock.findtext("./fx/wind/volume/min")), 0)
        self.assertAlmostEqual(float(stock.findtext("./fx/avfan/volume/max")), 0.1)
        root = ET.fromstring(gen_sounds.sound_xml([], base, "Aircraft/PA28/Sounds", (), "PA28"))
        self.assertEqual(float(root.findtext("./fx/wind/volume/min")), 0.0)
        fan = root.find("./fx/avfan")
        self.assertLessEqual(float(fan.findtext("volume/max")), gen_sounds.AVFAN_MAX)
        self.assertEqual(fan.findtext("condition/and/property"), "/sim/current-view/internal")
        self.assertEqual(fan.findtext("condition/and/greater-than/property"), "/fdm/jsbsim/libraries/av-fan-rpm")
        self.assertIsNone(fan.find("property"))
        # same ramp shape: full fan rpm (0.1 / factor) still reaches the new max
        self.assertAlmostEqual(float(fan.findtext("volume/factor")) * 0.1 / 0.00001089, gen_sounds.AVFAN_MAX, 6)
        # the Warrior keeps its own engine sounds, and gets no gear horn
        self.assertEqual(len(root.findall("./fx/engine")), 1)
        self.assertEqual(root.findall("./fx/gear-horn"), [])
        self.assertEqual(len(root.find("fx")), len(stock.find("fx")))

    def test_arrow_sound_file_gets_the_horn_on_the_fdm_property(self):
        import xml.etree.ElementTree as ET
        gear = open(os.path.join(ROOT, "aircraft", "fleet-round", "src", "pa28r-gear.xml")).read()
        prop = gen_sounds.GEAR_HORNS["PA28"]
        self.assertTrue(prop.startswith("/fdm/jsbsim/"))
        self.assertIn('name="%s"' % prop[len("/fdm/jsbsim/"):], gear)
        with tempfile.TemporaryDirectory() as td:
            base = os.path.join(td, "sound.xml")
            open(base, "w").write('<PropertyList><fx><engine><name>e</name><path>engine.wav</path>'
                                  '<property>/engines/engine[0]/running</property></engine></fx></PropertyList>')
            root = ET.fromstring(gen_sounds.sound_xml([(0, "piston")], base, "Aircraft/PA28/Sounds",
                                                      ("engine.wav",), "PA28", prop))
        horns = root.findall("./fx/gear-horn")
        self.assertEqual(len(horns), 1)
        h = horns[0]
        self.assertEqual(h.findtext("mode"), "looped")
        self.assertEqual(h.findtext("path"), "Aircraft/PA28/Sounds/real/gear-horn.wav")
        self.assertEqual(h.findtext("condition/and/greater-than/property"), prop)
        self.assertEqual(h.findtext("condition/and/property"), "/sim/current-view/internal")
        # planes without a horn entry are unchanged
        root2 = ET.fromstring(gen_sounds.sound_xml([(0, "piston")], None, None, (), "Cosmic-Citabria"))
        self.assertEqual(root2.findall("./fx/gear-horn"), [])


class SimGearLevelTests(unittest.TestCase):
    """What the generated sound files do under SimGear 2024.1.7's own volume/pitch rules (sg_xmlsound.py)."""

    @classmethod
    def setUpClass(cls):
        import xml.etree.ElementTree as ET
        sys.path.insert(0, HERE)
        import sg_xmlsound
        cls.sg = sg_xmlsound
        cls.piston = ET.fromstring(gen_sounds.sound_xml([(0, "piston")], None, None, (), "PA28"))
        cls.turbo = ET.fromstring(gen_sounds.sound_xml([(0, "turboprop")], None, None, (), "Cosmic-AT802"))

    def fx(self, root, name):
        for e in root.find("fx"):
            if (e.findtext("name") or "").strip() == name:
                return e
        self.fail("no sound named %s" % name)

    def test_no_negative_factor_anywhere(self):
        for root in (self.piston, self.turbo):
            for f in root.iter("factor"):
                self.assertGreaterEqual(float(f.text), 0.0)

    def test_idle_loop_fades_out_as_rpm_rises(self):
        idle = self.fx(self.piston, "idle-0")
        at = lambda r: self.sg.volume(idle, {"/engines/engine[0]/rpm": r})
        self.assertAlmostEqual(at(700), 0.85, 6)
        self.assertAlmostEqual(at(950), 0.85, 6)
        self.assertAlmostEqual(at(2250), 1.45 - 0.0006 * 2250, 6)
        self.assertEqual(at(2700), 0.0)
        self.assertGreater(at(1200), at(1800))

    def test_cruise_loop_fades_in_as_rpm_rises(self):
        cruise = self.fx(self.piston, "cruise-0")
        at = lambda r: self.sg.volume(cruise, {"/engines/engine[0]/rpm": r})
        self.assertEqual(at(600), 0.0)
        self.assertAlmostEqual(at(2250), 0.0005 * 2250 - 0.35, 6)
        self.assertAlmostEqual(at(2700), 1.0, 6)

    def test_every_ramp_is_the_clamped_line_it_was_written_as(self):
        # (sound, kind, property, factor, offset, lo, hi), as engine_fx() and extras() call _scaled()
        piston = [("idle-0", "volume", "/engines/engine[0]/rpm", -0.0006, 1.45, 0.0, 0.85),
                  ("idle-0", "pitch", "/engines/engine[0]/rpm", 1 / 950.0, 0, 0.55, 1.6),
                  ("cruise-0", "volume", "/engines/engine[0]/rpm", 0.0005, -0.35, 0.0, 1.0),
                  ("cruise-0", "pitch", "/engines/engine[0]/rpm", 1 / 2250.0, 0, 0.4, 1.35),
                  ("wind", "volume", "/velocities/airspeed-kt", 0.004, 0, 0, 0.6),
                  ("wind", "pitch", "/velocities/airspeed-kt", 0.002, 0.8, 0.8, 1.4),
                  ("roll", "volume", "/velocities/groundspeed-kt", 0.015, 0, 0, 0.7),
                  ("roll", "pitch", "/velocities/groundspeed-kt", 0.01, 0.6, 0.6, 1.3)]
        turbo = [("turboprop-0", "volume", "/engines/engine[0]/rpm", 0.00035, 0.25, 0.25, 1.0),
                 ("turboprop-0", "pitch", "/engines/engine[0]/rpm", 0.00018, 0.66, 0.75, 1.1)]
        for root, rows in ((self.piston, piston), (self.turbo, turbo)):
            for name, kind, prop, f, o, lo, hi in rows:
                e = self.fx(root, name)
                fn = self.sg.volume if kind == "volume" else self.sg.pitch
                for x in (0, 30, 80, 150, 400, 700, 950, 1500, 2000, 2250, 2700, 3500):
                    want = min(max(f * x + o, lo), hi)
                    self.assertAlmostEqual(fn(e, {prop: x}), want, 4, "%s %s at %s" % (name, kind, x))


if __name__ == "__main__":
    unittest.main(verbosity=2)
