#!/usr/bin/env python3
"""Plot a bench pattern recording: ground track (top) and height/airspeed over time (bottom).
Usage: plot-pattern.py RUN.csv OUT.png   (fgfs-mga, GPL-2.0-or-later)"""
import csv
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

rows = list(csv.DictReader(open(sys.argv[1], newline="")))
if not rows:
    sys.exit("no rows in " + sys.argv[1])
num = lambda k: [float(r[k]) for r in rows]
t, along, cross, agl, ias = num("t_s"), num("along_m"), num("cross_m"), num("agl_ft"), num("ias_kt")

fig, (a1, a2) = plt.subplots(2, 1, figsize=(9, 9), gridspec_kw={"height_ratios": [1.2, 1]})
phases = []
for r in rows:
    if not phases or phases[-1][0] != r["phase"]:
        phases.append((r["phase"], float(r["along_m"]), float(r["cross_m"]), float(r["t_s"])))
a1.plot(along, cross, lw=1.5)
a1.plot([0, 3700], [0, 0], color="0.4", lw=6, alpha=0.4, label="runway (threshold at 0)")
for name, x, y, _ in phases:
    a1.annotate(name, (x, y), fontsize=8, xytext=(4, 4), textcoords="offset points")
a1.set_xlabel("along the runway from the threshold (m)")
a1.set_ylabel("right of centreline (m)")
a1.set_title("Ground track, " + sys.argv[1].rsplit("/", 1)[-1])
a1.set_aspect("equal", adjustable="datalim")
a1.legend(loc="upper right", fontsize=8)
a1.grid(alpha=0.3)

a2.plot(t, agl, label="height above ground (ft)")
a2b = a2.twinx()
a2b.plot(t, ias, color="tab:orange", label="indicated airspeed (kt)")
for name, _, _, ts in phases:
    a2.axvline(ts, color="0.8", lw=0.8)
    a2.text(ts, max(agl) * 1.02, name, rotation=90, fontsize=7, va="bottom")
a2.set_xlabel("time (s)")
a2.set_ylabel("height above ground (ft)")
a2b.set_ylabel("indicated airspeed (kt)")
a2.grid(alpha=0.3)
fig.tight_layout()
fig.savefig(sys.argv[2], dpi=110)
