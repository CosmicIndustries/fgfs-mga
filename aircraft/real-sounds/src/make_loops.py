#!/usr/bin/env python3
"""Cut FlightGear engine sounds out of real recordings.

  make_loops.py profile FILE                 level per 0.5 s, to pick a steady stretch
  make_loops.py loop FILE START LEN OUT.wav  seamless loop: LEN s from START, ends crossfaded
  make_loops.py once FILE START LEN OUT.wav  one-shot: LEN s from START with short fades

Output: mono, 16-bit, 44.1 kHz, levelled to the same loudness (-18 dBFS RMS), a 25 Hz
high-pass for wind rumble and DC. A loop's last 0.35 s is blended into its start, so
FlightGear can repeat it with no click. Needs ffmpeg and numpy.
"""
import subprocess, sys, wave
import numpy as np

RATE = 44100
XFADE = 0.35
TARGET_RMS_DB = -18.0


def decode(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE),
                          "-af", "highpass=f=25", "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(np.float64)


def db(x):
    return 20 * np.log10(max(np.sqrt(np.mean(x * x)), 1e-9))


def level(x):
    return x * (10 ** ((TARGET_RMS_DB - db(x)) / 20))


def write(path, x):
    peak = np.max(np.abs(x))
    if peak > 0.98:
        x = x * (0.98 / peak)
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def profile(x):
    n = int(0.5 * RATE)
    for i in range(0, len(x) - n, n):
        seg = x[i:i + n]
        spec = np.abs(np.fft.rfft(seg * np.hanning(len(seg))))
        f = np.fft.rfftfreq(len(seg), 1 / RATE)
        cen = float(np.sum(f * spec) / max(np.sum(spec), 1e-9))
        print("%6.1f s  %6.1f dB  centroid %5.0f Hz" % (i / RATE, db(seg), cen))


def make_loop(x, start, length):
    a, n, xf = int(start * RATE), int(length * RATE), int(XFADE * RATE)
    seg = x[a:a + n + xf]
    if len(seg) < n + xf:
        sys.exit("recording too short for that loop")
    out = seg[:n].copy()
    t = np.linspace(0, np.pi / 2, xf)
    out[:xf] = seg[:xf] * np.sin(t) + seg[n:n + xf] * np.cos(t)   # equal-power blend of tail into head
    return level(out)


def make_once(x, start, length):
    a, n = int(start * RATE), int(length * RATE)
    out = x[a:a + n].copy()
    f = int(0.02 * RATE)
    out[:f] *= np.linspace(0, 1, f); out[-4 * f:] *= np.linspace(1, 0, 4 * f)
    return level(out)


if __name__ == "__main__":
    cmd, src = sys.argv[1], sys.argv[2]
    x = decode(src)
    if cmd == "profile":
        print("%s: %.1f s" % (src, len(x) / RATE)); profile(x)
    elif cmd in ("loop", "once"):
        start, length, out = float(sys.argv[3]), float(sys.argv[4]), sys.argv[5]
        y = make_loop(x, start, length) if cmd == "loop" else make_once(x, start, length)
        write(out, y); print("wrote %s (%.2f s)" % (out, len(y) / RATE))
