#!/usr/bin/env python3
"""Cosmic UFO (East Beach) wub-wub easter egg: the generated bass tone, and
that every file agrees on the one property Nasal/wub-wub.nas drives.

Run from anywhere: python3 aircraft/cosmic-ufo-east-beach/tests/test_wub_wub.py
"""
import filecmp
import math
import os
import re
import sys
import tempfile
import wave
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
AC_DIR = os.path.dirname(HERE)
REPO = os.path.dirname(os.path.dirname(AC_DIR))
sys.path.insert(0, AC_DIR)
import gen_wub_bass  # noqa: E402

FAILS = []


def check(cond, what):
    print(("PASS  " if cond else "FAIL  ") + what)
    if not cond:
        FAILS.append(what)


# --- the bass tone itself ---
# gen_wub_bass.main() requires its output directory to resolve inside the
# current working directory (the same path-injection guard generate_ufo_model.py
# uses), so run it from AC_DIR with a relative subdirectory name, not an
# arbitrary absolute tempdir elsewhere.
old_cwd = os.getcwd()
os.chdir(AC_DIR)
try:
    with tempfile.TemporaryDirectory(dir=AC_DIR) as t:
        gen_wub_bass.main([os.path.relpath(t, AC_DIR)])
        wav_path = os.path.join(t, "wub-bass.wav")
        with wave.open(wav_path) as w:
            check(w.getnchannels() == 1, "mono")
            check(w.getsampwidth() == 2, "16-bit")
            check(w.getframerate() == 44100, "44.1 kHz")
            dur = w.getnframes() / w.getframerate()
            check(1.5 < dur < 2.5, "about a 2 s loop (got %.2fs)" % dur)
            frames = w.readframes(w.getnframes())
        peak = max(abs(b) for b in __import__("struct").unpack("<%dh" % (len(frames) // 2), frames))
        check(peak < 32768, "no clipping")
        check(peak > 32768 * 0.5, "loud enough to be worth wobbling (peak %.0f%%)" % (100 * peak / 32768))
        check(os.path.getsize(wav_path) >= 8192, "past FlightGear's AeonWave minimum file size")
        check(filecmp.cmp(wav_path, os.path.join(AC_DIR, "Sounds", "wub-bass.wav"), shallow=False),
              "committed Sounds/wub-bass.wav matches what the generator makes now")
finally:
    os.chdir(old_cwd)

# --- every file agrees on the one property Nasal writes ---
nasal = open(os.path.join(AC_DIR, "Nasal", "wub-wub.nas")).read()
check('var LEVEL = "/sim/model/wub-wub/level"' in nasal, "Nasal defines the LEVEL property path")
m = re.search(r'var EM_R = "([^"]+)"', nasal)
em_r_path = m.group(1) if m else None
check(em_r_path == "/sim/model/wub-wub/em-r", "Nasal defines the em-r property path")

set_xml = ET.parse(os.path.join(AC_DIR, "cosmic-ufo-east-beach-set.xml")).getroot()
check(set_xml.findtext("sim/sound/path") == "Aircraft/cosmic-ufo-east-beach/Sounds/wub-sound.xml",
      "set.xml points at the wub-wub sound file")
check(set_xml.findtext("sim/nasal/wub_wub/file") == "Aircraft/cosmic-ufo-east-beach/Nasal/wub-wub.nas",
      "set.xml loads the wub-wub Nasal module")
script = set_xml.findtext("sim/input/keyboard/key/binding/script") or ""
check("wub_wub.toggle()" in script, "a key toggles it")

sound_xml = ET.parse(os.path.join(AC_DIR, "Sounds", "wub-sound.xml")).getroot()
check(sound_xml.findtext("fx/bass/condition/property") == "/sim/model/wub-wub/on",
      "the sound only plays once toggled on")
check(sound_xml.findtext("fx/bass/volume/property") == "/sim/model/wub-wub/level",
      "the sound's volume reads the same LEVEL property Nasal writes")

model_xml = ET.parse(os.path.join(AC_DIR, "cosmic-ufo.xml")).getroot()
anims = model_xml.findall("animation")
scale = next((a for a in anims if a.findtext("type") == "scale"), None)
check(scale is not None and scale.findtext("property") == "/sim/model/wub-wub/level",
      "the hull's scale pulse reads the same LEVEL property")
material = next((a for a in anims if a.findtext("type") == "material"), None)
check(material is not None and material.findtext("emission/red-prop") == "/sim/model/wub-wub/em-r",
      "the hull's glow reads the same em-r property Nasal writes")

ffb_xml = ET.parse(os.path.join(REPO, "launcher", "src", "fgfs-mga-ffb.xml")).getroot()
chunks = {c.findtext("name"): c.findtext("node") for c in ffb_xml.findall("generic/output/chunk")}
check(chunks.get("bass") == "/sim/model/wub-wub/level",
      "the force-feedback bridge reads the same LEVEL property")

print("\n%d failed" % len(FAILS))
sys.exit(1 if FAILS else 0)
