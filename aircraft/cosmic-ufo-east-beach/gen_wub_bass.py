#!/usr/bin/env python3
"""Cosmic UFO (East Beach): the wub-wub easter egg's bass carrier tone.

A plain, constant low drone - the wobble itself comes later, live, from
Nasal/wub-wub.nas modulating this loop's volume through Sounds/wub-sound.xml.
This script only needs to make something steady and loud enough in the
sub/bass range to wobble.

Mono, 16-bit, 44.1 kHz (matches aircraft/real-sounds' convention). Length is
an exact number of fundamental cycles so the loop has no seam - no crossfade
needed since this is synthesis, not a cut recording.

Usage: gen_wub_bass.py OUTDIR
"""
import math
import os
import re
import struct
import sys
import wave

RATE = 44100
FUNDAMENTAL_HZ = 58.0   # a deep, still-audible-on-laptop-speakers bass note
CYCLES = 116            # ~2 s loop
TARGET_PEAK = 0.9


def synth():
    period = CYCLES / FUNDAMENTAL_HZ
    n = round(period * RATE)
    out = []
    for i in range(n):
        t = i / RATE
        w = 2 * math.pi * FUNDAMENTAL_HZ * t
        # fundamental + a sub an octave down (weight) + a quiet 2nd harmonic (so it isn't a pure sine)
        x = 0.62 * math.sin(w) + 0.30 * math.sin(w / 2) + 0.12 * math.sin(2 * w)
        out.append(x)
    peak = max(abs(x) for x in out)
    if peak > 0:
        out = [x * (TARGET_PEAK / peak) for x in out]
    return out


def write(path, samples):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(x * 32767)) for x in samples))


def main(argv):
    if len(argv) != 1:
        print(__doc__)
        return 2
    raw_out = argv[0]
    if not re.fullmatch(r"[\w.][\w./-]*", raw_out) or ".." in raw_out.split("/"):
        raise ValueError("output directory argument contains disallowed characters or '..'")
    base = os.path.realpath(os.getcwd())
    outdir = os.path.realpath(raw_out)
    if os.path.commonpath([base, outdir]) != base:
        raise ValueError("output directory must be within the current working directory")
    os.makedirs(outdir, exist_ok=True)
    write(os.path.join(outdir, "wub-bass.wav"), synth())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
