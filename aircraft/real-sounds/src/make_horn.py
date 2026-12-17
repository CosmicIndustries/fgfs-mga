#!/usr/bin/env python3
"""Writes Sounds/gear-horn.wav, the Piper gear-up warning horn, for the Arrow (PA-28R-201).

Beep rate from the Piper POH: "The gear warning horn emits a 90 cycles per minute beeping
sound" (PA-44-180 Seminole POH, section 7; Piper uses the same horn on the Arrow III).
So one cycle is 60/90 = 0.667 s: tone for half, silence for half, and the file is exactly
one cycle so FlightGear can loop it without a gap or a click.
The tone itself is synthesised (no free recording of this horn was found): 2.9 kHz, the
usual pitch of the piezo horns in light-aircraft panels, with soft 5 ms edges.
Usage: make_horn.py [OUT.wav]   (default: ../Sounds/gear-horn.wav)"""
import os, sys
import numpy as np
import make_loops

CYCLES_PER_MIN = 90.0
TONE_HZ = 2900.0
ON_FRACTION = 0.5
EDGE_S = 0.005
LEVEL_DB = -18.0          # RMS of the tone part, same level as the engine pack


def horn():
    rate = make_loops.RATE
    n = int(round(rate * 60.0 / CYCLES_PER_MIN))      # 29400 samples
    on = int(round(n * ON_FRACTION))
    t = np.arange(on) / rate
    tone = np.sin(2 * np.pi * TONE_HZ * t)
    e = int(EDGE_S * rate)
    ramp = 0.5 - 0.5 * np.cos(np.pi * np.arange(e) / e)
    tone[:e] *= ramp
    tone[-e:] *= ramp[::-1]
    tone *= 10 ** (LEVEL_DB / 20) / np.sqrt(np.mean(tone ** 2))
    out = np.zeros(n)
    out[:on] = tone
    return out


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "..", "Sounds", "gear-horn.wav")
    make_loops.write(path, horn())
    print("wrote", path)


if __name__ == "__main__":
    main()
