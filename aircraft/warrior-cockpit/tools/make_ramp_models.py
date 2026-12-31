#!/usr/bin/env python3
"""Write the ramp models for the Warrior: a pair of wheel chocks and the tie-down ropes.

  python3 -I make_ramp_models.py OUT_DIR

Plain AC3D boxes and wedges, made here so nothing is copied from anywhere (GPL-2.0-or-later with fgfs-mga).
AC3D is y-up: a point (x, y, z) in FlightGear's model frame (z up) is written as (x, z, -y). The chocks lie
along x either side of the wheel and the ropes go straight up, so which way x points makes no difference.
Sizes: chocks 25 cm long, 18 cm wide, 12 cm high, yellow-painted wood, either side of a 6.00-6 main tyre
(radius 22 cm). Ropes 12 mm, from a ground anchor to the ring under the wing (1.20 m up) or on the tail skid
(1.10 m up); those heights come from the PA28's ground contact (z -1.257 m) and the wing and tail-skid
heights in its model, so they are close, not measured.
"""
import math
import os
import sys

MATS = [("yellow", (0.85, 0.68, 0.10)), ("rope", (0.80, 0.78, 0.70)), ("steel", (0.25, 0.25, 0.27))]


def mat_lines():
    out = []
    for name, (r, g, b) in MATS:
        out.append('MATERIAL "%s" rgb %.3f %.3f %.3f amb %.3f %.3f %.3f emis 0 0 0 spec 0.1 0.1 0.1 shi 8 trans 0'
                   % (name, r, g, b, r * 0.6, g * 0.6, b * 0.6))
    return out


def ac_point(p):
    x, y, z = p
    return (x, z, -y)


def poly(name, mat, verts, faces):
    """verts in FG frame, faces as vertex index lists (counter-clockwise seen from outside)."""
    lines = ['OBJECT poly', 'name "%s"' % name, 'numvert %d' % len(verts)]
    lines += ["%.4f %.4f %.4f" % ac_point(v) for v in verts]
    lines.append("numsurf %d" % len(faces))
    for f in faces:
        lines += ["SURF 0x10", "mat %d" % mat, "refs %d" % len(f)]
        lines += ["%d 0 0" % i for i in f]
    lines.append("kids 0")
    return lines


def box(name, mat, c, size):
    cx, cy, cz = c
    sx, sy, sz = (s / 2 for s in size)
    v = [(cx + dx * sx, cy + dy * sy, cz + dz * sz) for dz in (-1, 1) for dy in (-1, 1) for dx in (-1, 1)]
    f = [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]
    return poly(name, mat, v, f)


def wedge(name, mat, x0, length, width, height, facing):
    """Wedge on the ground from x0 to x0+length*facing, high end at x0 (against the tyre)."""
    x1 = x0 + length * facing
    w = width / 2
    v = [(x0, -w, 0), (x0, w, 0), (x1, w, 0), (x1, -w, 0), (x0, -w, height), (x0, w, height)]
    f = [[0, 3, 2, 1], [0, 1, 5, 4], [3, 0, 4], [1, 2, 5], [4, 5, 2, 3]]
    if facing < 0:
        f = [list(reversed(x)) for x in f]
    return poly(name, mat, v, f)


def rope(name, a, b, thick=0.012):
    """A square rope from a to b (FG frame)."""
    ax, ay, az = a
    bx, by, bz = b
    d = (bx - ax, by - ay, bz - az)
    n = math.sqrt(sum(c * c for c in d))
    d = tuple(c / n for c in d)
    up = (0, 0, 1) if abs(d[2]) < 0.9 else (1, 0, 0)
    u = (d[1] * up[2] - d[2] * up[1], d[2] * up[0] - d[0] * up[2], d[0] * up[1] - d[1] * up[0])
    un = math.sqrt(sum(c * c for c in u))
    u = tuple(c / un * thick / 2 for c in u)
    w = (d[1] * u[2] - d[2] * u[1], d[2] * u[0] - d[0] * u[2], d[0] * u[1] - d[1] * u[0])
    wn = math.sqrt(sum(c * c for c in w)) or 1
    w = tuple(c / wn * thick / 2 for c in w)
    corners = [(1, 1), (-1, 1), (-1, -1), (1, -1)]
    v = [tuple(p[k] + s * u[k] + t * w[k] for k in range(3)) for p in (a, b) for s, t in corners]
    f = [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [3, 2, 1, 0], [4, 5, 6, 7]]
    return poly(name, 1, v, f)


def write_ac(path, objects):
    lines = ["AC3Db"] + mat_lines() + ["OBJECT world", "kids %d" % len(objects)]
    for o in objects:
        lines += o
    with open(path, "w", encoding="ascii") as fh:
        fh.write("\n".join(lines) + "\n")


XML = """<?xml version="1.0" encoding="UTF-8"?>
<!-- fgfs-mga ramp item for the Warrior: {what}. Made by aircraft/warrior-cockpit/tools/make_ramp_models.py.
     Click it to {click}. GPL-2.0-or-later. -->
<PropertyList>
	<path>{ac}</path>
	<animation>
		<type>pick</type>
		{objects}
		<action>
			<button>0</button>
			<repeatable>false</repeatable>
			<binding><command>nasal</command><script>{script}</script></binding>
		</action>
		<hovered><binding><command>set-tooltip</command><tooltip-id>mga-ramp</tooltip-id><label>{tip}</label></binding></hovered>
	</animation>
</PropertyList>
"""


def main(out):
    os.makedirs(out, exist_ok=True)
    r = 0.22                       # tyre radius
    objs = [wedge("chock.front", 0, -(r * 0.75), 0.25, 0.18, 0.12, -1),
            wedge("chock.back", 0, r * 0.75, 0.25, 0.18, 0.12, 1),
            rope("chock.rope", (-(r * 0.75 + 0.20), 0.10, 0.03), (r * 0.75 + 0.20, 0.10, 0.03), 0.010)]
    write_ac(os.path.join(out, "chocks.ac"), objs)
    wing = [rope("tie.rope", (0.25, 0.30, 0.02), (0.0, 0.0, 1.20)),
            box("tie.anchor", 2, (0.25, 0.30, 0.01), (0.10, 0.10, 0.02))]
    write_ac(os.path.join(out, "tiedown-wing.ac"), wing)
    tail = [rope("tie.rope", (-0.40, 0.0, 0.02), (0.0, 0.0, 1.10)),
            box("tie.anchor", 2, (-0.40, 0.0, 0.01), (0.10, 0.10, 0.02))]
    write_ac(os.path.join(out, "tiedown-tail.ac"), tail)
    for name, what, click, script, tip, names in (
        ("chocks", "wheel chocks at one main wheel", "pull both pairs of chocks", "mgaCockpit.chocks(0);",
         "Wheel chocks (click to pull)", ["chock.front", "chock.back", "chock.rope"]),
        ("tiedown-wing", "a wing tie-down rope", "untie all three ropes", 'mgaCockpit.tiedown("all", 0);',
         "Tie-down rope (click to untie)", ["tie.rope", "tie.anchor"]),
        ("tiedown-tail", "the tail tie-down rope", "untie all three ropes", 'mgaCockpit.tiedown("all", 0);',
         "Tail tie-down rope (click to untie)", ["tie.rope", "tie.anchor"]),
    ):
        objects = "\n\t\t".join("<object-name>%s</object-name>" % n for n in names)
        with open(os.path.join(out, name + ".xml"), "w", encoding="utf-8") as fh:
            fh.write(XML.format(what=what, click=click, ac=name + ".ac", objects=objects, script=script, tip=tip))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
