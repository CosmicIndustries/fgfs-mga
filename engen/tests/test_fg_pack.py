#!/usr/bin/env python3
"""EnGen in FlightGear, offline: the loops repeat cleanly, the sound file cross-fades them to a sum of 1,
and mixing them the way FlightGear does gives the right firing frequency between loop RPMs. Volumes and
pitches are read with SimGear 2024.1.7's own rules (aircraft/real-sounds/tests/sg_xmlsound.py)."""
import os
import sys
import wave
import xml.etree.ElementTree as ET

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from paths import OUT, REPO, cruise_genome  # noqa: E402
sys.path.insert(0, os.path.join(REPO, "engen", "fg"))
sys.path.insert(0, os.path.join(REPO, "aircraft", "real-sounds", "src"))
sys.path.insert(0, os.path.join(REPO, "aircraft", "real-sounds", "tests"))
import make_fg_pack as mp  # noqa: E402
import gen_sounds  # noqa: E402
import sg_xmlsound as sg  # noqa: E402  SimGear 2024.1.7's own volume/pitch rules

LOOPS = os.path.join(OUT, "fg-pack", "Sounds", "engen")
BASE = os.path.join(OUT, "fg-pack", "base-sound.xml")
XML = os.path.join(OUT, "fg-pack", "engen-sound.xml")
PACK = "Aircraft/TEST/Sounds/engen"


def build():
    if not os.path.exists(XML):
        mp.make_loops(cruise_genome(), LOOPS, 500, 2750, 150)
        with open(BASE, "w") as fh:   # the real-recording sound file the fleet installer writes
            fh.write(gen_sounds.sound_xml([(0, "piston")], d="TEST"))
        mp.make_xml(BASE, XML, PACK, LOOPS, [0])


def read(path):
    with wave.open(path) as w:
        assert (w.getframerate(), w.getnchannels(), w.getsampwidth()) == (44100, 1, 2)
        d = w.readframes(w.getnframes())
    assert len(d) >= 8192, "AeonWave cannot load WAVs under 8 KB"
    return np.frombuffer(d, "<i2") / 32768.0


RPM = "/engines/engine[0]/rpm"


def vol(e, rpm):
    return sg.volume(e, {RPM: rpm})


def pit(e, rpm):
    return sg.pitch(e, {RPM: rpm})


def test_loops():
    build()
    loops = mp.read_loops(LOOPS)
    worst, ref = 0.0, None
    for lp in loops:
        y = read(os.path.join(LOOPS, lp["file"]))
        assert np.abs(y).max() < 0.96, "loop clips"
        step = np.abs(np.diff(y)).max()
        worst = max(worst, abs(y[0] - y[-1]) / step)          # the wrap must look like any other step
        if abs(lp["rpm"] - 2250) < 75:
            ref = 20 * np.log10(np.sqrt(np.mean(y ** 2)))
    print("loops: %d, %.0f to %.0f rpm, wrap jump %.2f of the largest in-loop step, %.1f dBFS at 2250 rpm"
          % (len(loops), loops[0]["rpm"], loops[-1]["rpm"], worst, ref))
    assert worst <= 1.0, "a loop clicks where it wraps"
    assert abs(ref + 18) < 0.5, "reference loop not at -18 dBFS"


def entries():
    build()
    fx = ET.parse(XML).getroot().find("fx")
    return fx, [e for e in fx if (e.findtext("name") or "").startswith("engen-0-")]


def test_xml_crossfade():
    fx, eng = entries()
    names = [e.findtext("name") for e in fx]
    for gone in ("idle-0", "cruise-0"):
        assert gone not in names, "recording loop %s still in" % gone
    for kept in ("start-0", "wind", "roll"):
        assert kept in names, "kept entry %s lost" % kept
    for f in fx.iter("factor"):
        assert float(f.text) >= 0, "a negative factor rises in SimGear instead of fading"
    worst, most = 0.0, 0
    for rpm in np.arange(0, 3500, 7.0):              # idle to past redline, and the ends beyond the loops
        v = [vol(e, rpm) for e in eng]
        worst = max(worst, abs(sum(v) - 1.0))
        most = max(most, sum(1 for x in v if x > 0))
    for e in eng:
        r = float(e.findtext("name").split("-")[-1])
        assert abs(vol(e, r) - 1.0) < 1e-9, "loop not at full volume at its own rpm"
        assert abs(pit(e, r) - 1.0) < 0.01, "pitch not 1 at the loop's own rpm"
    print("xml: %d EnGen entries, SimGear volumes sum to 1 within %.1e from 0 to 3500 rpm, at most %d loops at once"
          % (len(eng), worst, most))
    assert worst < 1e-9
    assert most <= 2, "more than two loops playing at once"


def mix_at(rpm, eng, secs=1.5, sr=44100):
    """what FlightGear plays at a steady rpm: each loop resampled by its pitch, weighted by its volume"""
    n = int(secs * sr)
    y = np.zeros(n)
    for e in eng:
        w = vol(e, rpm)
        if w <= 0:
            continue
        x = read(os.path.join(LOOPS, os.path.basename(e.findtext("path"))))
        pos = np.arange(n) * pit(e, rpm)
        y += w * np.interp(pos % len(x), np.arange(len(x) + 1), np.append(x, x[0]))
    return y


def test_firing_between_steps():
    _, eng = entries()
    worst = 0.0
    for rpm in (720.0, 1000.0, 1630.0, 2000.0, 2410.0):    # between loop rpms, where the cross-fade works
        y = mix_at(rpm, eng)
        nfft = 1 << 18
        X = np.abs(np.fft.rfft(y * np.hanning(len(y)), nfft))
        f = np.fft.rfftfreq(nfft, 1 / 44100.0)
        want = rpm * 4 / 120.0
        s = (f > want * 0.8) & (f < want * 1.2)
        got = f[s][np.argmax(X[s])]
        worst = max(worst, abs(got - want))
    print("mix: firing frequency within %.2f Hz of rpm x 4 / 120 at 5 in-between rpms" % worst)
    assert worst < 0.5


def test_mix_level():
    """the mix stays near the single-loop level: no pile-up of loops toward clipping"""
    _, eng = entries()
    one = None
    for e in eng:
        if e.findtext("name").endswith("-2300"):
            one = read(os.path.join(LOOPS, os.path.basename(e.findtext("path"))))
    ref = np.sqrt(np.mean(one ** 2))
    worst = 0.0
    for rpm in (720.0, 1000.0, 1630.0, 2000.0, 2300.0, 2410.0):
        y = mix_at(rpm, eng)
        worst = max(worst, np.abs(y).max())
        assert np.sqrt(np.mean(y ** 2)) < 2 * ref, "mix much louder than one loop at %d rpm" % rpm
    print("mix level: peak %.2f, under 2x one loop's level at 6 rpms" % worst)
    assert worst < 0.99, "mix clips"


if __name__ == "__main__":
    test_loops()
    test_xml_crossfade()
    test_firing_between_steps()
    test_mix_level()
    print("FlightGear pack tests passed")
