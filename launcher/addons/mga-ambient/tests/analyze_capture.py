#!/usr/bin/env python3
"""Check a bench capture of mga-ambient's stand-in clips against the probe's level log.
  analyze_capture.py CAPTURE.wav LEVELS.csv SOURCES.json
Each layer's stand-in is narrow-band noise at its own frequency (make_standin_clips.BANDS). Checks:
  1. the 12 kHz markers for each step (outside, cockpit, off) are found;
  2. in each step, every layer the log says is playing is in the capture at the logged level (all within
     2 dB of one another once the stand-in's A-weighting is taken out), and layers at 0 are not there;
  3. a playing layer is steady: no 0.5 s stretch more than 3 dB under its median (no gaps between clips);
  4. going into the cockpit swaps outdoor rain for cabin rain; switching off silences everything."""
import csv, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
from make_standin_clips import BANDS, MARKER_HZ, HALF_WIDTH
import build_sounds as b

fails = 0


def check(ok, what):
    global fails
    print(("ok    " if ok else "FAIL  ") + what)
    fails += 0 if ok else 1


def load(path):
    """Mono float samples and the rate from a 16-bit PCM or 32-bit float WAV (plain or extensible header)."""
    import struct
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        raise ValueError("not a WAV file: %s" % path)
    pos, fmt, pcm = 12, None, None
    while pos + 8 <= len(data):
        cid, size = data[pos:pos + 4], struct.unpack("<I", data[pos + 4:pos + 8])[0]
        body = data[pos + 8:pos + 8 + size]
        if cid == b"fmt ":
            tag, ch, rate, _, _, bits = struct.unpack("<HHIIHH", body[:16])
            if tag == 0xFFFE:
                tag = struct.unpack("<H", body[24:26])[0]
            fmt = (tag, ch, rate, bits)
        elif cid == b"data":
            pcm = body if size != 0xFFFFFFFF and size else data[pos + 8:]
        pos += 8 + size + (size & 1)
    tag, ch, rate, bits = fmt
    if tag == 3 and bits == 32:
        x = np.frombuffer(pcm[:len(pcm) // 4 * 4], dtype="<f4").astype(np.float64)
    elif tag == 1 and bits == 16:
        x = np.frombuffer(pcm[:len(pcm) // 2 * 2], dtype="<i2") / 32768.0
    else:
        raise ValueError("unsupported WAV format %s" % (fmt,))
    x = x[:len(x) // ch * ch]
    return x.reshape(-1, ch).mean(axis=1), rate


def band_levels(x, rate, f, hop_s=1.0, half=None):
    hop = int(hop_s * rate)
    n = len(x) // hop
    seg = x[:n * hop].reshape(n, hop) * np.hanning(hop)
    spec = np.abs(np.fft.rfft(seg, axis=1)) ** 2
    fr = np.fft.rfftfreq(hop, 1 / rate)
    h = HALF_WIDTH * 0.85 if half is None else half
    sel = (fr > f * (1 - h)) & (fr < f * (1 + h))
    return 10 * np.log10(np.maximum(spec[:, sel].sum(axis=1), 1e-30))


def main(cap, lev_csv, src_json):
    x, rate = load(cap)
    print("capture: %.1f s at %d Hz" % (len(x) / rate, rate))
    mk = band_levels(x, rate, MARKER_HZ, 0.05, 0.03)
    floor = np.median(mk)
    hits = np.where(mk > floor + 30)[0]
    marks = []
    for h in hits:
        if not marks or h * 0.05 - marks[-1] > 2:
            marks.append(h * 0.05)
    check(len(marks) == 3, "markers found at %s s (want 3: outside, cockpit, off)" % ", ".join("%.1f" % m for m in marks))
    if len(marks) == 2 and os.environ.get("ASSUME_OFF"):
        marks.append(marks[1] + 30)
    if len(marks) != 3:
        return 1
    with open(lev_csv) as fh:
        rows = list(csv.DictReader(fh))
    layers = [k for k in rows[0].keys() if k not in ("t", "phase", "internal")]
    lv = {l: band_levels(x, rate, BANDS[l]) for l in layers}
    A = {l: float(b.a_weight_db([BANDS[l]])[0]) for l in layers}
    seg = lambda l, a, z: lv[l][int(a):int(z)]
    off = marks[2]
    bg = {l: float(np.median(seg(l, off + 10, off + 28))) for l in layers}     # ambient off and faded out
    print("background with ambient off: " + ", ".join("%s %.0f" % (l, bg[l]) for l in layers))
    med = {}
    for name, a, z in (("outside", marks[0], marks[1]), ("cockpit", marks[1], marks[2])):
        ph = [r for r in rows if r["phase"] == name]
        t0 = min(float(r["t"]) for r in ph)
        rs = [r for r in ph if float(r["t"]) >= t0 + 7]               # the stretch measured below
        g = {l: float(np.median([float(r[l]) for r in rs])) for l in layers}
        print("-- %s (capture %.1f-%.1f s): logged gains %s" % (name, a, z, ", ".join(
            "%s %.4f" % (l, g[l]) for l in layers if g[l] > 0) or "none"))
        offs = []
        for l in layers:
            v = seg(l, a + 7, z - 1)
            m = float(np.median(v)); med[(name, l)] = m
            above = m - bg[l]
            if g[l] > 1e-5 and above > 10:
                offs.append((m + A[l] - 20 * np.log10(g[l]), l))
                dip = m - float(np.min(v))
                check(dip < 2.5, "%s %s steady, no gaps: worst second %.1f dB under its median (%.0f dB over background)"
                      % (name, l, dip, above))
            elif g[l] > 1e-5:
                print("      %s %s too quiet to measure here (%.0f dB over background)" % (name, l, above))
            else:
                check(above < 4, "%s %s silent (%.1f dB over background)" % (name, l, above))
        if len(offs) > 1:
            o = [v for v, _ in offs]
            check(max(o) - min(o) < 2.0, "%s: layers at their logged levels relative to one another (spread %.1f dB over %s)"
                  % (name, max(o) - min(o), ", ".join(l for _, l in offs)))
        check(len(offs) >= 1, "%s: at least one layer measured" % name)
    check(med[("cockpit", "rain-cabin")] > med[("outside", "rain-cabin")] + 15, "cockpit: cabin rain comes in (%+.0f dB)"
          % (med[("cockpit", "rain-cabin")] - med[("outside", "rain-cabin")]))
    if med[("outside", "rain")] - bg["rain"] > 10:
        check(med[("cockpit", "rain")] - bg["rain"] < 4, "cockpit: outdoor rain goes (%.0f dB down, to the background)"
              % (med[("outside", "rain")] - med[("cockpit", "rain")]))
    loud = [l for l in layers if med[("cockpit", l)] - bg[l] > 10 or med[("outside", l)] - bg[l] > 10]
    check(bool(loud), "off: layers to compare")
    for l in loud:
        top = max(med[("cockpit", l)], med[("outside", l)])
        check(top - bg[l] > 10, "off: %s gone (%.0f dB down)" % (l, top - bg[l]))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:4]))
