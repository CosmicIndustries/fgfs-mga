"""Southern leopard frog for mga-wildlife (fgfs-mga, GPL-2.0-or-later).

The deer and coyote come from Quaternius' CC0 animated animals (tools/quaternius_models.py); that pack has
no frog, so the frog is made here from simple lofted shapes. Its hind legs are two jointed parts that
FlightGear's rotate animations swing from properties the add-on sets for each hop.

Size (ENGINEERING ESTIMATE from field-guide values): about 8 cm body, green-brown, pale belly.

Authoring frame is FlightGear's model frame (x aft, nose along -x; y right; z up), origin on the ground
under the body centre. AC3D files are written y-up as SimGear expects: AC (x, y, z) = (x, z, -y).
"""
from __future__ import annotations

import math

SIDES = 8


class Mesh:
    def __init__(self, name: str):
        self.name = name
        self.verts: list[tuple[float, float, float]] = []
        self.faces: list[tuple[int, list[int]]] = []      # (material index, vertex indices)
        self.kids: list[Mesh] = []
        self.single_sided = False    # True: faces drawn from their front side only (SURF 0x10)

    def v(self, p) -> int:
        self.verts.append(tuple(p))
        return len(self.verts) - 1

    def f(self, mat: int, idx: list[int]):
        self.faces.append((mat, idx))

    def ring(self, c, ry, rz, n=SIDES, axis="x"):
        out = []
        for k in range(n):
            a = 2 * math.pi * k / n
            if axis == "x":
                out.append(self.v((c[0], c[1] + ry * math.cos(a), c[2] + rz * math.sin(a))))
        return out

    def loft(self, stations, mat_fn, n=SIDES, cap=True):
        """stations: list of (x, y, z, ry, rz). mat_fn(k, station_index) -> material per side."""
        rings = [self.ring((s[0], s[1], s[2]), s[3], s[4], n) for s in stations]
        for si in range(len(rings) - 1):
            a, b = rings[si], rings[si + 1]
            for k in range(n):
                k2 = (k + 1) % n
                self.f(mat_fn(k, si), [a[k], a[k2], b[k2], b[k]])
        if cap:
            self.f(mat_fn(n // 4, 0), list(reversed(rings[0])))
            self.f(mat_fn(n // 4, len(rings) - 2), list(rings[-1]))
        return rings

    def tube(self, p0, p1, r0, r1, mat, n=6, cap_end=True):
        d = [p1[i] - p0[i] for i in range(3)]
        L = math.sqrt(sum(x * x for x in d)) or 1e-6
        t = [x / L for x in d]
        ref = (0.0, 1.0, 0.0) if abs(t[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = cross(t, ref); u = norm(u)
        w = cross(t, u)
        rings = []
        for p, r in ((p0, r0), (p1, r1)):
            ring = []
            for k in range(n):
                a = 2 * math.pi * k / n
                ring.append(self.v([p[i] + r * (math.cos(a) * u[i] + math.sin(a) * w[i]) for i in range(3)]))
            rings.append(ring)
        a, b = rings
        for k in range(n):
            k2 = (k + 1) % n
            self.f(mat, [a[k], a[k2], b[k2], b[k]])
        self.f(mat, list(reversed(a)))
        if cap_end:
            self.f(mat, list(b))

    def cone(self, base, tip, r, mat, n=6):
        d = [tip[i] - base[i] for i in range(3)]
        L = math.sqrt(sum(x * x for x in d)) or 1e-6
        t = [x / L for x in d]
        ref = (0.0, 1.0, 0.0) if abs(t[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = norm(cross(t, ref)); w = cross(t, u)
        ring = [self.v([base[i] + r * (math.cos(2 * math.pi * k / n) * u[i] + math.sin(2 * math.pi * k / n) * w[i]) for i in range(3)]) for k in range(n)]
        ti = self.v(tip)
        for k in range(n):
            self.f(mat, [ring[k], ring[(k + 1) % n], ti])
        self.f(mat, list(reversed(ring)))

    def quad(self, pts, mat):
        self.f(mat, [self.v(p) for p in pts])


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def norm(a):
    L = math.sqrt(sum(x * x for x in a)) or 1e-6
    return tuple(x / L for x in a)


def fmt(v):
    s = "%.4f" % v
    return "0" if s in ("0.0000", "-0.0000") else s.rstrip("0").rstrip(".")


def write_ac(materials: list[tuple[str, tuple[float, float, float], float]], tops: list[Mesh]) -> str:
    out = ["AC3Db"]
    for name, rgb, trans in materials:
        out.append('MATERIAL "%s" rgb %.3f %.3f %.3f amb 0.35 0.35 0.35 emis 0 0 0 spec 0.06 0.06 0.06 shi 8 trans %.2f'
                   % (name, rgb[0], rgb[1], rgb[2], trans))
    out.append("OBJECT world")
    out.append("kids %d" % len(tops))

    def obj(m: Mesh):
        out.append("OBJECT poly")
        out.append('name "%s"' % m.name)
        out.append("crease 50.0")
        out.append("numvert %d" % len(m.verts))
        for x, y, z in m.verts:
            out.append("%s %s %s" % (fmt(x), fmt(z), fmt(-y)))     # FG model frame -> AC y-up
        out.append("numsurf %d" % len(m.faces))
        for mat, idx in m.faces:
            out.append("SURF 0x10" if m.single_sided else "SURF 0x30")  # shaded; double-sided unless asked
            out.append("mat %d" % mat)
            out.append("refs %d" % len(idx))
            for i in idx:
                out.append("%d 0 0" % i)
        out.append("kids %d" % len(m.kids))
        for k in m.kids:
            obj(k)

    for t in tops:
        obj(t)
    return "\n".join(out) + "\n"


# ---- legs: upper part with the lower part as its child, so the knee rides on the hip swing ----------
FROG_MATS = [("frog_back", (0.38, 0.45, 0.24), 0), ("frog_belly", (0.85, 0.84, 0.74), 0),
             ("frog_spot", (0.16, 0.18, 0.10), 0)]
F_BACK, F_BELLY, F_SPOT = range(3)


def frog() -> tuple[list, list[Mesh], dict]:
    n = SIDES
    body = Mesh("FrogBody")
    body.loft([(-0.040, 0, 0.016, 0.006, 0.005), (-0.030, 0, 0.018, 0.016, 0.010), (-0.010, 0, 0.019, 0.019, 0.011),
               (0.012, 0, 0.018, 0.018, 0.010), (0.030, 0, 0.016, 0.012, 0.008), (0.038, 0, 0.015, 0.005, 0.004)],
              lambda k, si: F_BELLY if k % n in (5, 6, 7) else (F_SPOT if (k + si) % 4 == 0 and k % n in (1, 2, 3) else F_BACK))
    for s in (1, -1):
        body.cone((-0.026, 0.010 * s, 0.024), (-0.026, 0.010 * s, 0.031), 0.004, F_SPOT, n=5)
    legs = []
    joints = {}
    # hind legs fold in a Z beside the body; the hop swings the thigh back and opens the shin
    for code, y in (("HL", -0.016), ("HR", 0.016)):
        up = Mesh("FrogLeg" + code)
        hip = (0.028, y, 0.014)
        knee = (0.0, y * 2.4, 0.010)
        foot = (0.034, y * 2.6, 0.002)
        up.tube(hip, knee, 0.006, 0.005, F_BACK, n=5)
        low = Mesh("FrogLeg" + code + "Low")
        low.tube(knee, foot, 0.005, 0.003, F_BACK, n=5)
        low.quad([(foot[0], foot[1] - 0.004, 0.001), (foot[0] + 0.016, foot[1] - 0.006, 0.001),
                  (foot[0] + 0.016, foot[1] + 0.006, 0.001), (foot[0], foot[1] + 0.004, 0.001)], F_BACK)
        up.kids.append(low)
        legs.append(up)
        joints[code] = {"hip": hip, "knee": knee, "fore": False}
    for code, y in (("FL", -0.014), ("FR", 0.014)):
        m = Mesh("FrogLeg" + code)
        m.tube((-0.020, y, 0.012), (-0.026, y * 1.6, 0.0), 0.003, 0.0025, F_BACK, n=5)
        legs.append(m)
    return FROG_MATS, [body] + legs, joints


def leg_anims(joints, codes=("FL", "FR", "HL", "HR")) -> list[dict]:
    """Hip swing (positive = leg forward) and knee bend (positive = flexed) for each leg."""
    out = []
    for code in codes:
        j = joints[code]
        lname = code.lower()
        out.append({"object": NAME_PREFIX[0] + "Leg" + code, "prop": "leg-%s/hip-deg" % lname, "factor": 1.0,
                    "center": j["hip"], "axis": (0, 1, 0)})
        # Fore carpus folds the foot back, hind hock swings it forward: opposite senses.
        out.append({"object": NAME_PREFIX[0] + "Leg" + code + "Low", "prop": "leg-%s/knee-deg" % lname,
                    "factor": -1.0 if j["fore"] else 1.0, "center": j["knee"], "axis": (0, 1, 0)})
    return out


NAME_PREFIX = [""]


def build_all() -> dict[str, tuple[str, list[str], list[dict]]]:
    """kind -> (AC text, top-level object names, animations)."""
    mats, tops, joints = frog()
    NAME_PREFIX[0] = "Frog"
    return {"frog": (write_ac(mats, tops), [t.name for t in tops], leg_anims(joints, ("HL", "HR")))}
