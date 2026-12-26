"""Santa's plane pulled by reindeer, for mga-wildlife (fgfs-mga, GPL-2.0-or-later), 2026-12-25.

The user's Christmas Easter egg (not an animal, not biology): Rudolph, with his glowing red nose, leads eight
reindeer in four pairs, and in place of a sleigh they pull a classic two-seat high-wing taildragger with Santa
at the controls. The plane is a plain generic shape made here, no real make, marking or livery. Its engine is
off and its propeller parked level, so the traces to the team run under it from the lower cowling.

Sizes (ENGINEERING ESTIMATES): a reindeer about 1.7 m nose to tail without the head and 1.1 m at the shoulder
(real reindeer are 1.5 to 2.0 m long and 0.85 to 1.4 m tall at the shoulder); the plane 6.6 m long with a
10.7 m span, about a 1940s two-seat trainer's size. Nav lights on the plane (red left wingtip, green right,
white tail) glow at night, as Rudolph's nose does.

Frame: FlightGear's model frame (x aft, nose along -x; y right; z up). Origin on the ground line under the
middle of the plane, so the team is ahead (-x).
"""
from __future__ import annotations

import math

from ground_models import Mesh, write_ac

MATS = [("red", (0.70, 0.06, 0.06), 0), ("gold", (0.85, 0.65, 0.15), 0),
        ("santa_red", (0.80, 0.05, 0.05), 0), ("fur_white", (0.95, 0.95, 0.93), 0),
        ("skin", (0.93, 0.75, 0.62), 0), ("black", (0.06, 0.05, 0.05), 0),
        ("sack", (0.55, 0.40, 0.22), 0), ("reindeer", (0.45, 0.30, 0.18), 0),
        ("reindeer_pale", (0.78, 0.68, 0.52), 0), ("antler", (0.62, 0.52, 0.38), 0),
        ("leather", (0.30, 0.18, 0.08), 0), ("nose_red", (0.95, 0.05, 0.03), 0),
        ("nose_glow", (1.00, 0.15, 0.10), 0.6), ("lantern", (1.00, 0.85, 0.40), 0),
        ("plane_yellow", (0.95, 0.78, 0.15), 0), ("plane_trim", (0.15, 0.15, 0.35), 0),
        ("glass", (0.25, 0.35, 0.45), 0.3), ("nav_red", (1.0, 0.1, 0.1), 0),
        ("nav_green", (0.1, 1.0, 0.2), 0), ("nav_white", (1.0, 1.0, 1.0), 0),
        ("metal", (0.60, 0.60, 0.62), 0), ("rope", (0.92, 0.90, 0.82), 0)]
(RED, GOLD, SANTA, FUR, SKIN, BLACK, SACK, DEER, PALE, ANTLER, LEATHER, NOSE, GLOW, LANTERN,
 YELLOW, TRIM, GLASS, NAV_R, NAV_G, NAV_W, METAL, ROPE) = range(len(MATS))
GLOWING = {"nose_red": (0.95, 0.05, 0.03), "nose_glow": (1.0, 0.15, 0.1), "lantern": (1.0, 0.8, 0.35),
           "nav_red": (1.0, 0.1, 0.1), "nav_green": (0.1, 1.0, 0.2), "nav_white": (1.0, 1.0, 1.0)}

NOSE_X = -2.0          # the plane's nose (its tail is at +4.6)
CZ = 1.15              # the plane's fuselage centre line above the ground line
HITCH = (NOSE_X + 0.25, 0.0, CZ - 0.30)   # where the traces meet, on the lower cowling under the parked propeller
PAIR_X = [-4.05, -6.75, -9.45, -12.15]   # body middles of the four pairs; Rudolph leads at -14.85
RUDOLPH_X = -14.85
PAIR_Y = 0.8


def sphere(m: Mesh, c, r, mat, n=8, rz=None):
    rz = r if rz is None else rz
    st = []
    for k in range(7):
        t = -1 + 2 * k / 6
        s = math.sqrt(max(0.0, 1 - t * t))
        st.append((c[0] + t * r, c[1], c[2], max(0.002, s * r), max(0.002, s * rz)))
    m.loft(st, lambda k, si: mat, n=n)


def box(m: Mesh, x0, x1, y0, y1, z0, z1, mat):
    p = [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    v = [m.v(q) for q in p]
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        m.f(mat, [v[i] for i in f])


# ---- reindeer -------------------------------------------------------------------------------------------
def reindeer(i: int, x0: float, y0: float, rudolph: bool):
    """Body, head and antlers in one mesh; each leg its own mesh so the gallop swings it from the hip."""
    tag = "Rudolph" if rudolph else "Reindeer%d" % i
    body = Mesh(tag + "Body")
    n = 8
    body.loft([(x0 + 0.88, y0, 1.18, 0.07, 0.07), (x0 + 0.68, y0, 1.10, 0.21, 0.27), (x0, y0, 1.08, 0.24, 0.30),
               (x0 - 0.60, y0, 1.12, 0.22, 0.31), (x0 - 0.80, y0, 1.16, 0.12, 0.18)],
              lambda k, si: PALE if k in (5, 6) or si == 0 else DEER, n=n)
    body.tube((x0 - 0.65, y0, 1.25), (x0 - 1.0, y0, 1.66), 0.13, 0.09, DEER, n=6)       # neck
    body.tube((x0 - 0.70, y0, 1.22), (x0 - 0.78, y0, 1.32), 0.15, 0.14, RED, n=8)        # collar
    for s in (-1, 1):
        body.cone((x0 - 0.80, y0 + 0.14 * s, 1.30), (x0 - 0.82, y0 + 0.20 * s, 1.22), 0.035, GOLD, n=5)   # bells
    body.loft([(x0 - 0.90, y0, 1.74, 0.09, 0.10), (x0 - 1.05, y0, 1.72, 0.09, 0.09), (x0 - 1.25, y0, 1.64, 0.06, 0.06),
               (x0 - 1.36, y0, 1.60, 0.035, 0.035)], lambda k, si: DEER, n=6)          # head
    for s in (-1, 1):
        body.cone((x0 - 0.95, y0 + 0.07 * s, 1.80), (x0 - 0.90, y0 + 0.17 * s, 1.88), 0.03, DEER, n=4)   # ears
        base = (x0 - 0.98, y0 + 0.05 * s, 1.82)
        tip = (x0 - 0.78, y0 + 0.32 * s, 2.28)
        body.tube(base, tip, 0.025, 0.015, ANTLER, n=4)                                  # antler beam
        for t, d in ((0.35, (-0.18, 0.02, 0.14)), (0.65, (-0.14, 0.08, 0.16))):          # two tines forward
            p = tuple(base[k] + t * (tip[k] - base[k]) for k in range(3))
            body.tube(p, (p[0] + d[0], p[1] + d[1] * s, p[2] + d[2]), 0.015, 0.01, ANTLER, n=4)
    body.cone((x0 + 0.86, y0, 1.22), (x0 + 0.98, y0, 1.30), 0.05, FUR, n=5)             # tail
    meshes = [body]
    if rudolph:
        nose = Mesh("RudolphNose")
        sphere(nose, (x0 - 1.40, y0, 1.60), 0.055, NOSE)
        glow = Mesh("RudolphGlow")
        sphere(glow, (x0 - 1.40, y0, 1.60), 0.15, GLOW)
        meshes += [nose, glow]
    else:
        sphere(body, (x0 - 1.39, y0, 1.60), 0.035, BLACK, n=6)
    anims = []
    for code, hip, mid, hoof, fore in (("FL", -0.55, -0.60, -0.55, True), ("FR", -0.55, -0.60, -0.55, True),
                                       ("HL", 0.55, 0.70, 0.60, False), ("HR", 0.55, 0.70, 0.60, False)):
        y = y0 + (-0.13 if code[1] == "L" else 0.13)
        leg = Mesh(tag + "Leg" + code)
        h = (x0 + hip, y, 1.00)
        m = (x0 + mid, y, 0.55)
        f = (x0 + hoof, y, 0.16)
        leg.tube(h, m, 0.07, 0.05, DEER, n=5)
        leg.tube(m, f, 0.045, 0.035, DEER, n=5)
        box(leg, f[0] - 0.05, f[0] + 0.05, y - 0.04, y + 0.04, f[2] - 0.07, f[2], BLACK)  # hoof
        meshes.append(leg)
        # Two gallop phases: pair members and alternate pairs step out of time, as a team does.
        ph = (i + (1 if code[1] == "R" else 0)) % 2
        anims.append({"object": leg.name, "prop": "gallop-%s-%d" % ("fore" if fore else "hind", ph), "factor": 1.0,
                      "center": h, "axis": (0, 1, 0)})
    return meshes, anims


def harness() -> Mesh:
    """Leather traces from the plane's lower cowling to each pair and on to Rudolph, and Santa's reins."""
    m = Mesh("Harness")
    m.tube((NOSE_X + 0.10, 0, CZ - 0.30), (NOSE_X + 0.45, 0, CZ - 0.30), 0.04, 0.04, METAL, n=5)   # hitch bar
    for s in (-1, 1):
        prev = (HITCH[0], 0.10 * s, HITCH[2])
        for x0 in PAIR_X:
            y = PAIR_Y * s
            m.tube(prev, (x0 + 0.55, y + 0.20 * s, 1.10), 0.02, 0.02, LEATHER, n=4)     # trace to the rump
            m.tube((x0 + 0.55, y + 0.22 * s, 1.10), (x0 - 0.60, y + 0.20 * s, 1.15), 0.02, 0.02, LEATHER, n=4)
            prev = (x0 - 0.70, y + 0.18 * s, 1.18)
        m.tube(prev, (RUDOLPH_X + 0.55, 0.20 * s, 1.12), 0.02, 0.02, LEATHER, n=4)
        m.tube((RUDOLPH_X + 0.55, 0.22 * s, 1.12), (RUDOLPH_X - 0.60, 0.20 * s, 1.16), 0.02, 0.02, LEATHER, n=4)
    # one long rein from Santa's side window to Rudolph, the way a driver keeps the leader in hand
    m.tube((NOSE_X + 1.6, -0.42, CZ + 0.10), (RUDOLPH_X - 0.95, -0.06, 1.62), 0.01, 0.01, LEATHER, n=4)
    return m


# ---- Santa, at the controls in the left seat -------------------------------------------------------------------
def santa() -> Mesh:
    x, y, z = NOSE_X + 1.75, -0.18, CZ                 # seat, under the cabin glass
    m = Mesh("Santa")
    m.tube((x, y, z - 0.30), (x, y, z + 0.18), 0.20, 0.16, SANTA, n=8)                      # coat
    m.tube((x, y, z - 0.15), (x, y, z - 0.09), 0.205, 0.20, BLACK, n=8)                     # belt
    m.tube((x, y, z + 0.15), (x, y, z + 0.21), 0.17, 0.16, FUR, n=8)                        # collar fur
    sphere(m, (x, y, z + 0.31), 0.11, SKIN)                                                 # head
    m.cone((x - 0.08, y, z + 0.28), (x - 0.13, y, z + 0.05), 0.10, FUR, n=8)                # beard
    m.tube((x, y, z + 0.37), (x, y, z + 0.42), 0.12, 0.12, FUR, n=8)                        # hat band
    m.cone((x, y, z + 0.41), (x + 0.20, y, z + 0.50), 0.11, SANTA, n=8)                     # hat, laid back under the roof
    sphere(m, (x + 0.21, y, z + 0.50), 0.035, FUR, n=6)                                     # pompom
    for s in (-1, 1):
        m.tube((x, y + 0.16 * s, z + 0.10), (x - 0.30, y + 0.12 * s, z - 0.05), 0.05, 0.045, SANTA, n=6)  # arms
        sphere(m, (x - 0.32, y + 0.12 * s, z - 0.06), 0.04, BLACK, n=6)                     # mittens on the yoke
    return m


# ---- the plane ----------------------------------------------------------------------------------------
def plane() -> list[Mesh]:
    nx = NOSE_X
    cz = CZ
    m = Mesh("Plane")

    def P(x, y, z):
        return (nx + x, y, cz + z)

    st = [(0.00, 0.26, 0.28, -0.02), (0.30, 0.38, 0.42, 0.0), (1.20, 0.42, 0.50, 0.04), (2.20, 0.40, 0.52, 0.06),
          (3.00, 0.33, 0.42, 0.08), (4.50, 0.20, 0.28, 0.12), (6.20, 0.07, 0.12, 0.18), (6.60, 0.03, 0.06, 0.20)]
    m.loft([(nx + x, 0, cz + dz, ry, rz) for x, ry, rz, dz in st],
           lambda k, si: GLASS if si == 2 and k in (0, 1, 2, 3) else (TRIM if k in (0, 3) and si >= 1 else YELLOW), n=8)
    m.cone(P(0.02, 0, -0.02), P(-0.22, 0, -0.02), 0.14, RED, n=8)                          # spinner
    for s in (-1, 1):                                                                     # propeller parked level
        m.quad([P(-0.08, 0.10 * s, -0.05), P(-0.08, 0.93 * s, -0.04), P(-0.10, 0.93 * s, 0.03),
                P(-0.10, 0.10 * s, 0.02)], METAL)
    box(m, nx + 1.0, nx + 2.6, -5.35, 5.35, cz + 0.55, cz + 0.70, YELLOW)                  # high wing
    box(m, nx + 1.0, nx + 2.6, -5.38, -5.35, cz + 0.55, cz + 0.70, TRIM)
    box(m, nx + 1.0, nx + 2.6, 5.35, 5.38, cz + 0.55, cz + 0.70, TRIM)
    box(m, nx + 1.2, nx + 1.35, -5.42, -5.38, cz + 0.58, cz + 0.67, NAV_R)                 # left wingtip, red
    box(m, nx + 1.2, nx + 1.35, 5.38, 5.42, cz + 0.58, cz + 0.67, NAV_G)                   # right wingtip, green
    box(m, nx + 6.62, nx + 6.70, -0.03, 0.03, cz + 0.16, cz + 0.24, NAV_W)                 # tail light
    for s in (-1, 1):
        for x in (1.4, 2.3):                                                              # V struts
            m.tube(P(x, 0.38 * s, -0.30), P(1.85, 2.6 * s, 0.55), 0.03, 0.03, METAL, n=4)
        m.tube(P(1.0, 0.30 * s, -0.42), P(0.9, 0.90 * s, -1.08), 0.04, 0.04, METAL, n=4)  # main gear legs
        wheel = [P(0.9, (0.84 if s > 0 else -0.98), -1.12), P(0.9, (0.98 if s > 0 else -0.84), -1.12)]
        m.tube(wheel[0], wheel[1], 0.27, 0.27, BLACK, n=10)
    m.tube(P(6.2, 0, -0.02), P(6.35, 0, -0.30), 0.02, 0.02, METAL, n=4)                    # tailwheel
    m.tube(P(6.35, -0.04, -0.33), P(6.35, 0.04, -0.33), 0.07, 0.07, BLACK, n=8)
    box(m, nx + 5.6, nx + 6.6, -1.6, 1.6, cz + 0.12, cz + 0.17, YELLOW)                    # tailplane
    m.quad([P(5.85, 0, 0.17), P(6.65, 0, 0.17), P(6.65, 0, 1.05), P(6.25, 0, 1.10)], YELLOW)   # fin and rudder
    m.quad([P(6.35, 0.002, 0.30), P(6.65, 0.002, 0.30), P(6.65, 0.002, 0.95), P(6.35, 0.002, 0.98)], TRIM)
    m.quad([P(6.35, -0.002, 0.30), P(6.65, -0.002, 0.30), P(6.65, -0.002, 0.95), P(6.35, -0.002, 0.98)], TRIM)
    return [m]


def build_all():
    tops, anims = [], []
    k = 0
    for x0 in PAIR_X:
        for s in (-1, 1):
            ms, an = reindeer(k, x0, PAIR_Y * s, False)
            tops += ms; anims += an; k += 1
    ms, an = reindeer(k, RUDOLPH_X, 0.0, True)
    tops += ms; anims += an
    tops.append(harness())
    tops.append(santa())
    tops += plane()
    ac = write_ac(MATS, tops)
    lines = ac.split("\n")
    for i, line in enumerate(lines):
        if line.startswith("MATERIAL"):
            name = line.split('"')[1]
            if name in GLOWING:
                lines[i] = line.replace("emis 0 0 0", "emis %.2f %.2f %.2f" % GLOWING[name])
    ac = "\n".join(lines)
    # Rudolph's nose follows mga-seasons' Red nose switch (red-nose), as the deer's noses do.
    anims = [{"type": "select-obj", "object": "RudolphNose", "prop": "red-nose"},
             {"type": "select-obj", "object": "RudolphGlow", "prop": "red-nose"}] + anims
    return {"santa": (ac, [t.name for t in tops], anims)}
