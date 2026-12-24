#!/usr/bin/env python3
"""Test-only stand-in clips for the bench: every layer is narrow-band noise at its own frequency, cut and
levelled by build_sounds.py exactly like a real recording, so a capture of what FlightGear played shows each
layer's level and any gap. Never installed. Usage: make_standin_clips.py SOURCES.json OUT_SOUNDS_DIR"""
import json, os, sys
import numpy as np
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
import build_sounds as b

# centre frequency of each layer's stand-in (Hz); bands +-12 %, far enough apart to tell apart
BANDS = {"rain": 500, "rain-heavy": 700, "rain-cabin": 950, "wind": 1300, "birds-song": 1800,
         "birds-calls": 2500, "insects-night": 3400, "cicadas": 4500, "frogs": 6000, "traffic": 8000}
EVENT_HZ, EVENT_HALF = 9800, 0.05     # event stand-ins (dogs, voices): short bursts, between traffic and the marker
MARKER_HZ = 12000
HALF_WIDTH = 0.12


def standin(f, seconds, rng):
    x = rng.standard_normal(int(seconds * b.RATE))
    return b.band(x, f * (1 - HALF_WIDTH), f * (1 + HALF_WIDTH))


def main(src_path, out):
    with open(src_path) as fh:
        src = json.load(fh)
    os.makedirs(out, exist_ok=True)
    rng = np.random.default_rng(1)
    xml = ['<?xml version="1.0" encoding="UTF-8"?>', "<PropertyList>"]
    for layer, spec in src["layers"].items():
        if spec["kind"] == "event":
            files = []
            n = int(round((spec["length_s"] - b.GAP_S) * b.RATE))
            for k in range(spec["variants"]):
                x = b.band(rng.standard_normal(n), EVENT_HZ * (1 - EVENT_HALF), EVENT_HZ * (1 + EVENT_HALF))
                x *= np.hanning(n) ** 2                                   # one burst, quiet at the ends
                x *= 10 ** ((b.TARGET_DBA_FS - max(b.frame_db(b.a_weighted(x), b.RATE))) / 20)
                name = "%s-%d.wav" % (layer, k + 1)
                b.write_wav(os.path.join(out, name), x)
                files.append(name)
            xml += ["  <layer>", "    <name>%s</name>" % layer, "    <kind>event</kind>",
                    "    <length-s type=\"double\">%g</length-s>" % spec["length_s"]]
            xml += ["    <file>%s</file>" % f for f in files] + ["  </layer>"]
            continue
        x = standin(BANDS[layer], 4 + spec["variants"] * spec["length_s"] * 1.05, rng)
        speeds = b.speeds_for(spec["kind"], spec["variants"])     # as the real cutter plays them
        files = []
        for k in range(spec["variants"]):
            name = "%s-%d.wav" % (layer, k + 1)
            b.write_wav(os.path.join(out, name), b.make_clip(x, 1 + k * spec["length_s"] * 1.03, spec["length_s"],
                                                             speed=speeds[k]))
            files.append(name)
        xml += ["  <layer>", "    <name>%s</name>" % layer, "    <length-s type=\"double\">%g</length-s>" % spec["length_s"]]
        xml += ["    <file>%s</file>" % f for f in files] + ["  </layer>"]
    xml.append("</PropertyList>")
    with open(os.path.join(out, "clips.xml"), "w") as fh:
        fh.write("\n".join(xml) + "\n")
    t = np.arange(int(0.08 * b.RATE)) / b.RATE
    b.write_wav(os.path.join(out, "marker.wav"), 0.5 * np.sin(2 * np.pi * MARKER_HZ * t) * np.hanning(len(t)))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
