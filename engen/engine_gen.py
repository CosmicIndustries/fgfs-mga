#!/usr/bin/env python3
"""engine_gen.py - GEN v0: rebuild engine sound from a fitted harmonic genome and an RPM curve.

The genome is what engine_analyze.py saves: amplitude and phase of harmonics k = 1..K of the
720-degree crank cycle (k that are multiples of the cylinder count N are the firing harmonics,
the rest carry cylinder-to-cylinder unevenness).

    y(t) = sum_k A_k(rpm(t)) * cos(2*pi*k*phase(t) + theta_k)      phase(t) = integral of rpm/120 dt

RPM scaling (v0, one measured operating point): the exhaust resonances sit at fixed frequencies in Hz,
so each harmonic family (firing / other) keeps an amplitude-versus-Hz envelope taken from the genome
and re-reads it at the new harmonic frequencies. Phases are kept. level_exp is an overall level
exponent, 0 until multi-RPM recordings calibrate it.
Known limit: one operating point cannot say how phases or the envelope move with RPM or load.
"""
import argparse
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import engine_analyze as ea  # noqa: E402


def load_genome(path):
    r = json.load(open(path))
    g = r["genome"]
    return {
        "rpm_ref": float(r["rpm"]),
        "cyl": int(r["cyl"]),
        "amp": np.array(g["harm_amp"], dtype=np.float64),
        "phase": np.array(g["harm_phase"], dtype=np.float64),
        "drift": float(r.get("rpm_drift_over_clip", 0.0)),
    }


def amps_at_rpm(gn, rpm, level_exp=0.0, f_max=2000.0):
    """harmonic amplitudes A_k (k = 1..K) at a given RPM"""
    N, K = gn["cyl"], len(gn["amp"])
    ks = np.arange(1, K + 1)
    f_ref = ks * gn["rpm_ref"] / 120.0
    f_new = ks * rpm / 120.0
    out = np.zeros(K)
    logA = np.log(np.maximum(gn["amp"], 1e-12))
    for sel in (ks % N == 0, ks % N != 0):
        if sel.sum() < 2:
            continue
        out[sel] = np.exp(np.interp(f_new[sel], f_ref[sel], logA[sel]))
    out *= (rpm / gn["rpm_ref"]) ** level_exp
    out[f_new > f_max] = 0.0
    return out


def render(gn, rpm_curve, sr=44100, level_exp=0.0, ctrl_hz=200.0, f_max=2000.0):
    """rpm_curve: array of rpm per audio sample. Returns the audio array."""
    n = len(rpm_curve)
    ph = np.concatenate([[0.0], np.cumsum((rpm_curve[1:] + rpm_curve[:-1]) * 0.5)]) / (120.0 * sr)
    # control-rate amplitudes, interpolated to audio rate
    nc = max(2, int(n / sr * ctrl_hz) + 1)
    tc = np.linspace(0, n - 1, nc)
    rc = np.interp(tc, np.arange(n), rpm_curve)
    Ac = np.stack([amps_at_rpm(gn, r, level_exp, f_max) for r in rc])      # (nc, K)
    y = np.zeros(n)
    ta = np.arange(n)
    for k in range(1, len(gn["amp"]) + 1):
        Ak = np.interp(ta, tc, Ac[:, k - 1])
        if not Ak.any():
            continue
        y += Ak * np.cos(2 * np.pi * k * ph + gn["phase"][k - 1])
    return y


def constant_rpm(rpm, secs, sr=44100, drift=0.0):
    t = np.arange(int(secs * sr)) / sr
    return rpm * (1.0 + drift * (t / (len(t) / sr) - 0.5))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("genome_json")
    ap.add_argument("--rpm", type=float, help="constant RPM (default: the genome's own)")
    ap.add_argument("--ramp", type=float, nargs=2, metavar=("FROM", "TO"))
    ap.add_argument("--secs", type=float, default=4.0)
    ap.add_argument("--level-exp", type=float, default=0.0)
    ap.add_argument("--out", default="gen.wav")
    a = ap.parse_args()
    gn = load_genome(a.genome_json)
    sr = 44100
    n = int(a.secs * sr)
    if a.ramp:
        curve = np.linspace(a.ramp[0], a.ramp[1], n)
    else:
        curve = np.full(n, a.rpm if a.rpm else gn["rpm_ref"])
    y = render(gn, curve, sr, a.level_exp)
    ea.write_wav(a.out, y, sr)
    print("wrote %s  rms=%.4f peak=%.4f" % (a.out, np.sqrt(np.mean(y ** 2)), np.abs(y).max()))


if __name__ == "__main__":
    main()
