#!/usr/bin/env python3
"""make_fg_pack.py - put EnGen engine sound into a FlightGear aircraft, as a separate sound file.

  make_fg_pack.py loops GENOME_JSON OUTDIR [--rpm-min 500 --rpm-max 2750 --step 150]
      Render one seamless EnGen loop per RPM step into OUTDIR (engen-0500.wav, ...). Each loop holds a
      whole number of 720 degree cycles, so it repeats without a click. Levels keep EnGen's own
      relative loudness; the loop nearest the genome's reference RPM sits at -18 dBFS RMS, like the
      real-recording pack.
  make_fg_pack.py xml BASE_SOUND_XML OUT_XML PACK_PATH LOOPDIR [--engine 0 ...]
      Copy an aircraft sound file, drop the real-recording piston idle/cruise loops for the given
      engines, and add one EnGen loop per RPM step instead, cross-faded on /engines/engine[n]/rpm:
      each loop's volume is a triangle centred on its RPM, written as a <table> (the lowest loop stays
      full below its RPM, the highest above), so neighbouring loops always sum to 1, and its pitch
      is rpm / loop rpm.
      Everything else in the base file (start sound, wind, gear, positions) is kept.

The base file is only read. Use the result with --prop:/sim/sound/path=Aircraft/<dir>/<OUT_XML>,
or point the aircraft's -set.xml at it.
"""
import argparse
import copy
import os
import re
import sys
import tempfile
import wave
import xml.etree.ElementTree as ET

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import engine_analyze as ea  # noqa: E402
import engine_gen as eg  # noqa: E402

SR = 44100
# Folders this tool may read and write: the home folder (aircraft, checkouts), the temp folder (tests).
SAFE_ROOTS = tuple(os.path.realpath(r) for r in (os.path.expanduser("~"), tempfile.gettempdir()))
LOOP_SECS = 1.0
TARGET_RMS = 10 ** (-18 / 20)     # -18 dBFS, same level as the real-recording pack


def loop_samples(rpm, secs=LOOP_SECS, sr=SR):
    """whole crank cycles near `secs`: returns (samples, exact rpm that fits them)"""
    cycles = max(1, int(round(rpm / 120.0 * secs)))
    n = int(round(cycles * 120.0 * sr / rpm))
    return n, 120.0 * cycles * sr / n


def rpm_steps(lo, hi, step):
    return [float(r) for r in np.arange(lo, hi + step / 2, step)]


def _in_safe_root(path):
    for root in SAFE_ROOTS:
        if os.path.commonpath([root, path]) == root:
            return True
    return False


def make_loops(genome_json, outdir, lo, hi, step):
    outdir = os.path.realpath(outdir)
    genome_json = os.path.realpath(genome_json)
    if not (_in_safe_root(outdir) and _in_safe_root(genome_json)):
        raise ValueError("make_loops: paths must be inside the home or temp folder")
    gn = eg.load_genome(genome_json)
    os.makedirs(outdir, exist_ok=True)
    raw = []
    for r in rpm_steps(lo, hi, step):
        n, r_exact = loop_samples(r)
        y = eg.render(gn, np.full(n, r_exact), SR)
        raw.append((r, r_exact, y))
    ref = min(raw, key=lambda t: abs(t[0] - gn["rpm_ref"]))
    gain = TARGET_RMS / np.sqrt(np.mean(ref[2] ** 2))
    peak = max(np.abs(y).max() for _, _, y in raw) * gain
    if peak > 0.95:                       # keep every loop clear of clipping, same gain for all
        gain *= 0.95 / peak
    out = []
    for r, r_exact, y in raw:
        name = "engen-%04d.wav" % int(round(r))
        ea.write_wav(os.path.join(outdir, name), y * gain, SR)
        out.append({"file": name, "rpm": r, "rpm_exact": r_exact, "samples": len(y)})
    with open(os.path.join(outdir, "loops.txt"), "w") as fh:
        fh.write("# EnGen loops from %s (reference %.1f rpm, %d cylinders), made by engen/fg/make_fg_pack.py\n"
                 % (os.path.basename(genome_json), gn["rpm_ref"], gn["cyl"]))
        for o in out:
            fh.write("%s %.3f %.3f %d\n" % (o["file"], o["rpm"], o["rpm_exact"], o["samples"]))
    return out


def read_loops(loopdir):
    listing = os.path.realpath(os.path.join(loopdir, "loops.txt"))
    if not _in_safe_root(listing):
        raise ValueError("read_loops: %s is outside the home and temp folders" % loopdir)
    out = []
    for line in open(listing):
        if line.startswith("#") or not line.strip():
            continue
        f, r, rx, n = line.split()
        out.append({"file": f, "rpm": float(r), "rpm_exact": float(rx), "samples": int(n)})
    return out


def _scaled(tag, prop, factor, offset, lo, hi):
    e = ET.Element(tag)
    for k, v in (("property", prop), ("factor", factor), ("offset", offset), ("min", lo), ("max", hi)):
        ET.SubElement(e, k).text = repr(float(v)) if not isinstance(v, str) else v
    return e


def _table(tag, prop, points):
    """<volume>/<pitch> as a SimGear <table>: straight lines between the points, the end values held
    outside them. (Two <volume> entries with factor/offset don't make a triangle in SimGear 2024.1: it
    clamps factor * prop first, adds the offset outside the clamp, and turns a negative factor into a
    rise, so every loop played at full volume at once.)"""
    e = ET.Element(tag)
    t = ET.SubElement(ET.SubElement(e, "expression"), "table")
    ET.SubElement(t, "property").text = prop
    for x, y in points:
        en = ET.SubElement(t, "entry")
        ET.SubElement(en, "ind").text = "%.10g" % x
        ET.SubElement(en, "dep").text = "%.10g" % y
    return e


def fade_points(r, step, first=False, last=False):
    """Triangle centred on r, zero one step either side; the first loop holds 1 below r, the last above."""
    pts = [] if first else [(r - step, 0.0)]
    pts.append((r, 1.0))
    if not last:
        pts.append((r + step, 0.0))
    return pts


def loop_fx(idx, loop, step, pack, position, first=False, last=False):
    eng = "/engines/engine[%d]/" % idx
    rpm, r = eng + "rpm", loop["rpm"]
    e = ET.Element("engine")
    ET.SubElement(e, "name").text = "engen-%d-%04d" % (idx, int(round(r)))
    ET.SubElement(e, "mode").text = "looped"
    ET.SubElement(e, "path").text = pack.rstrip("/") + "/" + loop["file"]
    c = ET.SubElement(e, "condition")
    ET.SubElement(c, "property").text = eng + "running"
    e.append(_table("volume", rpm, fade_points(r, step, first, last)))
    e.append(_scaled("pitch", rpm, 1.0 / loop["rpm_exact"], 0.0, 0.8, 1.25))   # offset 0: pitch = rpm / loop rpm
    if position is not None:
        e.append(copy.deepcopy(position))
        ET.SubElement(e, "reference-dist").text = "10"
        ET.SubElement(e, "max-dist").text = "3000"
    return e


def _engine_fx_to_drop(fxroot, engines, drop):
    """the base file's recording loops for these engines: [(element, path, engine index)]"""
    out = []
    for fx in fxroot:
        path = (fx.findtext("path") or "").strip()
        if not any(d in path for d in drop):
            continue
        m = re.search(r"/engines/engine(?:\[(\d+)\])?/", ET.tostring(fx, encoding="unicode"))
        i = int(m.group(1) or 0) if m else None
        if i in engines:
            out.append((fx, path, i))
    return out


def make_xml(base, out_xml, pack, loopdir, engines, drop=("piston-idle", "piston-cruise")):
    base, out_xml = os.path.realpath(base), os.path.realpath(out_xml)
    if not (_in_safe_root(base) and _in_safe_root(out_xml)):
        raise ValueError("make_xml: files must be inside the home or temp folder")
    loops = read_loops(loopdir)
    step = loops[1]["rpm"] - loops[0]["rpm"]
    root = ET.parse(base).getroot()
    fxroot = root.find("fx")
    positions, dropped = {}, []
    for fx, path, i in _engine_fx_to_drop(fxroot, engines, drop):
        if i not in positions and fx.find("position") is not None:
            positions[i] = fx.find("position")
        fxroot.remove(fx)
        dropped.append(path)
    for i in engines:
        for k, lp in enumerate(loops):
            fxroot.append(loop_fx(i, lp, step, pack, positions.get(i), k == 0, k == len(loops) - 1))
    ET.indent(root, space="  ")
    txt = ('<?xml version="1.0"?>\n<!-- Generated by fgfs-mga engen/fg/make_fg_pack.py from %s:\n'
           '     the piston idle/cruise recordings are replaced by EnGen loops cross-faded on rpm. -->\n'
           % os.path.basename(base)) + ET.tostring(root, encoding="unicode") + "\n"
    with open(out_xml, "w") as fh:
        fh.write(txt)
    return dropped


def _allowed(path):
    """A path from the command line, resolved, and refused unless it is inside the home or temp folder."""
    p = os.path.realpath(os.path.expanduser(path))
    if not _in_safe_root(p):
        raise SystemExit("make_fg_pack.py: %s is outside the home and temp folders; not touching it" % path)
    return p


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    a1 = sub.add_parser("loops")
    a1.add_argument("genome_json")
    a1.add_argument("outdir")
    a1.add_argument("--rpm-min", type=float, default=500.0)
    a1.add_argument("--rpm-max", type=float, default=2750.0)
    a1.add_argument("--step", type=float, default=150.0)
    a2 = sub.add_parser("xml")
    a2.add_argument("base")
    a2.add_argument("out_xml")
    a2.add_argument("pack", help="Aircraft/<dir>/Sounds/engen as FlightGear sees it")
    a2.add_argument("loopdir", help="the same folder on disk (holds loops.txt)")
    a2.add_argument("--engine", type=int, action="append")
    a = ap.parse_args()
    if a.cmd == "loops":
        for o in make_loops(_allowed(a.genome_json), _allowed(a.outdir), a.rpm_min, a.rpm_max, a.step):
            print("%s  %.1f rpm  %d samples" % (o["file"], o["rpm_exact"], o["samples"]))
    else:
        out_xml = _allowed(a.out_xml)
        d = make_xml(_allowed(a.base), out_xml, a.pack, _allowed(a.loopdir), a.engine or [0])
        print("wrote %s, replaced %d recording entries: %s" % (out_xml, len(d), ", ".join(d)))


if __name__ == "__main__":
    main()
