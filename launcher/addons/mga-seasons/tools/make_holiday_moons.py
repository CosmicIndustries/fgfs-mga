#!/usr/bin/env python3
"""Write the holiday moon models for mga-seasons (fgfs-mga, GPL-2.0-or-later).

    make_holiday_moons.py [OUTDIR]     (default: ../Models)

Each model is sized to sit RANGE_M from the eye and look a little bigger than the moon (0.95 deg
across; FlightGear draws the moon about 0.6 deg), so it covers it. AC3D axes: y up; the face looks along -x, which
holiday-moon.nas turns toward the viewer. Everything is self-lit (emissive), like the moon.
"""
import math
import os
import sys

RANGE_M = 2000.0
R = RANGE_M * math.tan(math.radians(0.475))    # radius for a 0.95 deg disc

class Mesh:
    def __init__(self):
        self.mats = []
        self.v = []
        self.s = []            # (mat, [i...], flags)
    def mat(self, name, rgb, emis=1.0, spec=0.2, shi=20):
        e = tuple(c * emis for c in rgb)
        self.mats.append((name, rgb, e, spec, shi))
        return len(self.mats) - 1
    def vert(self, p):
        self.v.append(p)
        return len(self.v) - 1
    def face(self, m, idx, flags=0x10):
        self.s.append((m, idx, flags))
    def write(self, path):
        out = ["AC3Db"]
        for n, rgb, e, sp, sh in self.mats:
            out.append('MATERIAL "%s" rgb %.3f %.3f %.3f  amb %.3f %.3f %.3f  emis %.3f %.3f %.3f  spec %.2f %.2f %.2f  shi %d  trans 0'
                       % ((n,) + rgb + rgb + e + (sp, sp, sp, sh)))
        out += ["OBJECT world", "kids 1", "OBJECT poly", 'name "holiday-moon"', "crease 40", "numvert %d" % len(self.v)]
        out += ["%.4f %.4f %.4f" % p for p in self.v]
        out.append("numsurf %d" % len(self.s))
        for m, idx, fl in self.s:
            out += ["SURF 0x%02x" % fl, "mat %d" % m, "refs %d" % len(idx)] + ["%d 0 0" % i for i in idx]
        out.append("kids 0")
        with open(path, "w") as fh:
            fh.write("\n".join(out) + "\n")

def ball(mesh, radius_fn, mat_fn, nlat=24, nlon=40, flags=0x10):
    """A ball: radius_fn(lat, lon) -> (rx, ry, rz) scale, mat_fn(lat, lon) -> material."""
    rows = []
    for i in range(nlat + 1):
        lat = -math.pi / 2 + math.pi * i / nlat
        row = []
        for j in range(nlon):
            lon = 2 * math.pi * j / nlon
            sx, sy, sz = radius_fn(lat, lon)
            row.append(mesh.vert((sx * math.cos(lat) * math.cos(lon), sy * math.sin(lat), sz * math.cos(lat) * math.sin(lon))))
        rows.append(row)
    for i in range(nlat):
        for j in range(nlon):
            a, b = rows[i][j], rows[i][(j + 1) % nlon]
            c, d = rows[i + 1][(j + 1) % nlon], rows[i + 1][j]
            lat = -math.pi / 2 + math.pi * (i + 0.5) / nlat
            lon = 2 * math.pi * (j + 0.5) / nlon
            mesh.face(mat_fn(lat, lon), [a, b, c, d], flags)

def cylinder(mesh, m, y0, y1, r0, r1, n=12, x=0.0, z=0.0):
    lo = [mesh.vert((x + r0 * math.cos(2 * math.pi * k / n), y0, z + r0 * math.sin(2 * math.pi * k / n))) for k in range(n)]
    hi = [mesh.vert((x + r1 * math.cos(2 * math.pi * k / n), y1, z + r1 * math.sin(2 * math.pi * k / n))) for k in range(n)]
    for k in range(n):
        mesh.face(m, [lo[k], hi[k], hi[(k + 1) % n], lo[(k + 1) % n]])
    mesh.face(m, list(reversed(hi)), 0x10)
    mesh.face(m, lo, 0x10)

def earclip(pts):
    """Triangles (index triples) for a simple polygon, by ear clipping."""
    n = len(pts)
    area = sum(pts[i][0] * pts[(i + 1) % n][1] - pts[(i + 1) % n][0] * pts[i][1] for i in range(n))
    order = list(range(n)) if area > 0 else list(reversed(range(n)))
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    def inside(p, a, b, c):
        return cross(a, b, p) >= 0 and cross(b, c, p) >= 0 and cross(c, a, p) >= 0
    tris = []
    guard = 0
    while len(order) > 3 and guard < 10000:
        guard += 1
        for k in range(len(order)):
            i0, i1, i2 = order[k - 1], order[k], order[(k + 1) % len(order)]
            a, b, c = pts[i0], pts[i1], pts[i2]
            if cross(a, b, c) <= 1e-12:
                continue
            if any(inside(pts[j], a, b, c) for j in order if j not in (i0, i1, i2)):
                continue
            tris.append((i0, i1, i2))
            del order[k]
            break
        else:
            break
    if len(order) == 3:
        tris.append(tuple(order))
    return tris

def flat_poly(mesh, m, pts_yz, x, flags=0x20):
    """A flat shape in the y-z plane at x (two-sided), points as (y, z), cut into triangles."""
    idx = [mesh.vert((x, y, z)) for y, z in pts_yz]
    for t in earclip(pts_yz):
        mesh.face(m, [idx[t[0]], idx[t[1]], idx[t[2]]], flags)

def slab(mesh, m, outline_yz, x0, x1):
    """An outline (y, z) extruded from x0 to x1 (x0 < x1, -x is the front)."""
    front = [mesh.vert((x0, y, z)) for y, z in outline_yz]
    back = [mesh.vert((x1, y, z)) for y, z in outline_yz]
    n = len(outline_yz)
    for t in earclip(outline_yz):
        mesh.face(m, [front[t[0]], front[t[1]], front[t[2]]], 0x20)
        mesh.face(m, [back[t[2]], back[t[1]], back[t[0]]], 0x20)
    for k in range(n):
        mesh.face(m, [front[k], front[(k + 1) % n], back[(k + 1) % n], back[k]], 0x10)

def heart_outline(scale, n=48, cy=0.0, cz=0.0, rot=0.0):
    pts = []
    for k in range(n):
        t = 2 * math.pi * k / n
        z = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        z, y = z / 17.0 * scale, y / 17.0 * scale
        cr, sr = math.cos(rot), math.sin(rot)
        pts.append((cy + y * cr - z * sr, cz + y * sr + z * cr))
    return pts

def pumpkin(path):
    m = Mesh()
    orange = m.mat("pumpkin", (1.0, 0.45, 0.05), 0.85)
    glow = m.mat("candle", (1.0, 0.85, 0.2), 1.0)
    stem = m.mat("stem", (0.35, 0.45, 0.12), 0.7)
    def rad(lat, lon):
        rib = 1.0 - 0.08 * (1 - abs(math.cos(5 * lon)))
        return (R * rib, R * 0.9, R * rib)
    ball(m, rad, lambda la, lo: orange)
    cylinder(m, stem, R * 0.75, R * 1.05, R * 0.12, R * 0.08, x=R * 0.03)
    fx = -R * 1.002            # just in front of the face side (-x)
    s = R
    for y, z in ((0.25, -0.35), (0.25, 0.35)):          # eyes: triangles
        flat_poly(m, glow, [(s * (y - 0.13), s * (z - 0.15)), (s * (y - 0.13), s * (z + 0.15)), (s * (y + 0.17), s * z)], fx)
    flat_poly(m, glow, [(s * -0.02, s * -0.08), (s * -0.02, s * 0.08), (s * 0.12, 0)], fx)   # nose
    mouth = [(-0.25, -0.55), (-0.18, -0.38), (-0.30, -0.25), (-0.20, -0.08), (-0.32, 0.08), (-0.20, 0.25),
             (-0.30, 0.38), (-0.18, 0.55), (-0.38, 0.42), (-0.52, 0.0), (-0.38, -0.42)]
    flat_poly(m, glow, [(s * y, s * z) for y, z in mouth], fx)
    m.write(path)

def ornament(path):
    m = Mesh()
    red = m.mat("glass", (0.85, 0.05, 0.08), 0.8, spec=0.9, shi=90)
    gold = m.mat("gold", (1.0, 0.78, 0.25), 0.9, spec=0.9, shi=90)
    white = m.mat("frost", (0.95, 0.95, 1.0), 0.9)
    def mat(lat, lon):
        if abs(lat) < 0.07: return gold
        if abs(abs(lat) - 0.35) < 0.04: return white
        return red
    ball(m, lambda la, lo: (R * 0.92, R * 0.92, R * 0.92), mat)
    cylinder(m, gold, R * 0.86, R * 1.06, R * 0.22, R * 0.22, n=16)
    # the hanging loop: a ring of short cylinders in the x-y plane... kept as a thin ring of quads
    ring = []
    for k in range(16):
        a = 2 * math.pi * k / 16
        ring.append((R * 0.12 * math.cos(a), R * 1.18 + R * 0.12 * math.sin(a)))
    for k in range(16):
        y0, z0 = ring[k][1], ring[k][0]
        y1, z1 = ring[(k + 1) % 16][1], ring[(k + 1) % 16][0]
        flat_poly(m, gold, [(y0, z0), (y1, z1), (y1 * 0.98 + 0.02 * R * 1.18, z1 * 0.7), (y0 * 0.98 + 0.02 * R * 1.18, z0 * 0.7)], 0.0)
    m.write(path)

def egg(path):
    m = Mesh()
    cols = [m.mat("pink", (1.0, 0.6, 0.75), 0.9), m.mat("sky", (0.55, 0.75, 1.0), 0.9),
            m.mat("butter", (1.0, 0.92, 0.5), 0.9), m.mat("mint", (0.6, 0.95, 0.7), 0.9),
            m.mat("lilac", (0.8, 0.65, 1.0), 0.9)]
    def rad(lat, lon):
        k = 0.78 + 0.12 * math.sin(lat)           # narrower at the top
        return (R * k, R * 1.1, R * k)
    def mat(lat, lon):
        zig = 0.08 * math.sin(8 * lon)
        band = int((lat + math.pi / 2 + zig) / (math.pi / 7))
        return cols[band % len(cols)]
    ball(m, rad, mat, nlat=28, nlon=48)
    m.write(path)

def heart(path):
    m = Mesh()
    red = m.mat("heart", (0.95, 0.1, 0.25), 0.9, spec=0.6, shi=60)
    pts = heart_outline(R * 1.45, cy=R * 0.2)    # big enough that the moon doesn't show at the notch or the point
    slab(m, red, pts, -R * 0.18, R * 0.18)
    m.write(path)

def shamrock(path):
    m = Mesh()
    green = m.mat("clover", (0.15, 0.75, 0.25), 0.85)
    stem = m.mat("stem", (0.1, 0.5, 0.15), 0.8)
    for k, rot in enumerate((0.0, 2.094, -2.094)):
        # each leaf is a heart with its point at the centre
        ly, lz = 0.55 * R * math.cos(rot), 0.55 * R * math.sin(rot)
        pts = heart_outline(R * 0.74, cy=ly, cz=lz, rot=rot + math.pi)
        slab(m, green, pts, -R * 0.1 - 0.01 * k, R * 0.1)
    # the middle where the three leaves meet, so the moon doesn't show between them
    slab(m, green, [(0.6 * R * math.cos(a), 0.6 * R * math.sin(a)) for a in [2 * math.pi * j / 24 for j in range(24)]],
         -R * 0.095, R * 0.095)
    slab(m, stem, [(-R * 0.2, -R * 0.05), (-R * 1.05, R * 0.25), (-R * 1.05, R * 0.38), (-R * 0.2, R * 0.08)], -R * 0.06, R * 0.06)
    m.write(path)

def disco(path):
    m = Mesh()
    shades = [m.mat("mirror%d" % k, (c, c, c * 1.05 if c < 0.95 else c), 1.0, spec=1.0, shi=120)
              for k, c in enumerate((0.55, 0.7, 0.85, 1.0))]
    def mat(lat, lon):
        return shades[(int(lat * 40) * 7 + int(lon * 25) * 3) % 4]
    ball(m, lambda la, lo: (R * 0.95, R * 0.95, R * 0.95), mat, nlat=18, nlon=36, flags=0x00)   # flat facets
    cylinder(m, shades[0], R * 0.9, R * 1.15, R * 0.06, R * 0.06, n=8)
    m.write(path)

SHAPES = {"pumpkin": pumpkin, "ornament": ornament, "egg": egg, "heart": heart, "shamrock": shamrock, "disco-ball": disco}

def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Models")
    os.makedirs(out, exist_ok=True)
    for name, f in SHAPES.items():
        f(os.path.join(out, "moon-%s.ac" % name))
    print("wrote %d holiday moons to %s (range %.0f m, radius %.2f m)" % (len(SHAPES), out, RANGE_M, R))

if __name__ == "__main__":
    main()
