"""Ground animals for mga-wildlife: white-tailed deer, coyote, southern leopard frog (fgfs-mga, GPL-2.0-or-later).

Made here from simple lofted shapes, not downloaded: the CC0 model sites (Quaternius, poly.pizza)
can't be reached from the cloud bench, and FlightGear has no skinned (rigged) animation anyway. Each
leg is two jointed parts that FlightGear's rotate animations swing from properties the add-on sets
every frame (walk, trot, gallop, the frog's hop), the same way the sparrow's wings flap.

Sizes (ENGINEERING ESTIMATES from field-guide values, not measured specimens):
  deer    white-tailed doe/young buck: about 0.95 m at the shoulder, 1.6 m nose to tail, winter
          grey-brown coat, white belly, throat and tail underside; antlers selectable (Georgia bucks
          carry them from about September until they drop them in January to March)
  coyote  about 0.6 m at the shoulder, 1.15 m nose to tail tip, grizzled buff-grey, black tail tip
  frog    southern leopard frog, about 8 cm body, green-brown, pale belly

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
            out.append("SURF 0x30")                                   # shaded, double-sided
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
def leg(name, hip, knee, foot, r_hip, r_knee, r_foot, coat, hoof, hoof_len=0.04):
    up = Mesh(name)
    up.tube(hip, knee, r_hip, r_knee, coat)
    low = Mesh(name + "Low")
    low.tube(knee, (foot[0], foot[1], foot[2] + hoof_len), r_knee * 0.9, r_foot, coat)
    low.tube((foot[0], foot[1], foot[2] + hoof_len), foot, r_foot * 1.05, r_foot * 1.2, hoof)
    up.kids.append(low)
    return up


def quadruped(spec):
    """spec: dict of stations and joints; returns (materials, top meshes, joints)."""
    return spec


# ---- white-tailed deer -------------------------------------------------------------------------------
DEER_MATS = [("deer_coat", (0.42, 0.35, 0.27), 0), ("deer_white", (0.86, 0.84, 0.79), 0),
             ("deer_dark", (0.09, 0.08, 0.07), 0), ("deer_antler", (0.62, 0.55, 0.44), 0),
             ("deer_back", (0.36, 0.30, 0.23), 0)]
COAT, WHITE, DARK, ANTLER, BACK = range(5)


def deer() -> tuple[list, list[Mesh], dict]:
    n = SIDES
    # sides 0..7 run round the ring from +y (right) through +z (top); 5,6,7 are the underside
    def torso_mat(k, si):
        a = k % n
        if a in (5, 6, 7):
            return WHITE if 1 <= si <= 4 else COAT
        if a in (2,):
            return BACK
        return COAT
    body = Mesh("DeerBody")
    body.loft([(-0.64, 0, 0.80, 0.09, 0.12), (-0.55, 0, 0.81, 0.15, 0.20), (-0.32, 0, 0.80, 0.17, 0.22),
               (0.0, 0, 0.79, 0.175, 0.215), (0.30, 0, 0.81, 0.17, 0.20), (0.52, 0, 0.83, 0.15, 0.17),
               (0.64, 0, 0.84, 0.09, 0.10)], torso_mat)
    # neck and head: the neck turns about the chest (grazing, alert), the head rides on it
    neck = Mesh("DeerNeck")
    neck.loft([(-0.55, 0, 0.88, 0.10, 0.13), (-0.66, 0, 1.02, 0.085, 0.10), (-0.76, 0, 1.15, 0.07, 0.08)],
              lambda k, si: WHITE if k % n in (5, 6) else COAT)
    head = Mesh("DeerHead")
    head.loft([(-0.73, 0, 1.20, 0.075, 0.08), (-0.82, 0, 1.19, 0.07, 0.07), (-0.93, 0, 1.15, 0.05, 0.05),
               (-1.01, 0, 1.12, 0.035, 0.036)],
              lambda k, si: DARK if si == 2 else (WHITE if (k % n in (5, 6) and si == 1) else COAT))
    for s in (1, -1):
        head.quad([(-0.72, 0.05 * s, 1.25), (-0.79, 0.065 * s, 1.25), (-0.79, 0.19 * s, 1.34), (-0.72, 0.18 * s, 1.37)], COAT)
        head.quad([(-0.82, 0.058 * s, 1.21), (-0.835, 0.058 * s, 1.21), (-0.835, 0.06 * s, 1.225), (-0.82, 0.06 * s, 1.225)], DARK)
    antlers = Mesh("DeerAntlers")
    for s in (1, -1):
        pts = [(-0.76, 0.04 * s, 1.26), (-0.74, 0.12 * s, 1.36), (-0.80, 0.19 * s, 1.43), (-0.90, 0.17 * s, 1.47), (-0.98, 0.11 * s, 1.47)]
        for a, b in zip(pts, pts[1:]):
            antlers.tube(a, b, 0.014, 0.011, ANTLER, n=5)
        for base, tip in (((-0.78, 0.17 * s, 1.41), (-0.76, 0.17 * s, 1.55)),
                          ((-0.88, 0.175 * s, 1.465), (-0.87, 0.16 * s, 1.58)),
                          ((-0.75, 0.08 * s, 1.31), (-0.82, 0.07 * s, 1.36))):
            antlers.tube(base, tip, 0.01, 0.006, ANTLER, n=5)
    head.kids.append(antlers)
    neck.kids.append(head)
    tail = Mesh("DeerTail")
    tail.loft([(0.63, 0, 0.88, 0.055, 0.03), (0.68, 0, 0.80, 0.06, 0.028), (0.72, 0, 0.70, 0.035, 0.02)],
              lambda k, si: WHITE if k % n in (4, 5, 6, 7) else COAT)
    legs = []
    joints = {}
    for code, x_hip, x_knee, x_foot, z_hip, z_knee, r0, r1, fore in (
            ("FL", -0.42, -0.42, -0.43, 0.74, 0.40, 0.05, 0.03, True),
            ("FR", -0.42, -0.42, -0.43, 0.74, 0.40, 0.05, 0.03, True),
            ("HL", 0.40, 0.50, 0.45, 0.76, 0.44, 0.065, 0.032, False),
            ("HR", 0.40, 0.50, 0.45, 0.76, 0.44, 0.065, 0.032, False)):
        y = 0.095 if code[1] == "R" else -0.095
        name = "DeerLeg" + code
        legs.append(leg(name, (x_hip, y, z_hip), (x_knee, y, z_knee), (x_foot, y, 0.0), r0, r1, 0.02, COAT, DARK))
        joints[code] = {"hip": (x_hip, y, z_hip), "knee": (x_knee, y, z_knee), "fore": fore}
    joints["neck"] = (-0.56, 0, 0.90)
    joints["tail"] = (0.63, 0, 0.88)
    tops = [body, neck, tail] + legs
    return DEER_MATS, tops, joints


# ---- coyote -----------------------------------------------------------------------------------------
COY_MATS = [("coy_coat", (0.52, 0.46, 0.38), 0), ("coy_tawny", (0.62, 0.46, 0.30), 0),
            ("coy_pale", (0.82, 0.78, 0.68), 0), ("coy_dark", (0.10, 0.09, 0.08), 0),
            ("coy_back", (0.40, 0.36, 0.31), 0)]
C_COAT, C_TAWNY, C_PALE, C_DARK, C_BACK = range(5)


def coyote() -> tuple[list, list[Mesh], dict]:
    n = SIDES
    body = Mesh("CoyBody")
    body.loft([(-0.42, 0, 0.52, 0.06, 0.08), (-0.34, 0, 0.53, 0.10, 0.13), (-0.12, 0, 0.53, 0.11, 0.13),
               (0.12, 0, 0.52, 0.095, 0.11), (0.32, 0, 0.53, 0.09, 0.10), (0.42, 0, 0.54, 0.06, 0.06)],
              lambda k, si: C_PALE if (k % n in (5, 6, 7) and 1 <= si <= 3) else (C_BACK if k % n == 2 else C_COAT))
    neck = Mesh("CoyNeck")
    neck.loft([(-0.36, 0, 0.58, 0.075, 0.085), (-0.44, 0, 0.65, 0.065, 0.07), (-0.50, 0, 0.71, 0.06, 0.065)],
              lambda k, si: C_PALE if k % n in (5, 6) else C_COAT)
    head = Mesh("CoyHead")
    head.loft([(-0.49, 0, 0.74, 0.06, 0.06), (-0.56, 0, 0.73, 0.055, 0.05), (-0.64, 0, 0.70, 0.03, 0.03),
               (-0.71, 0, 0.68, 0.018, 0.018)],
              lambda k, si: C_DARK if si == 2 else (C_PALE if k % n in (5, 6) else C_TAWNY))
    for s in (1, -1):
        head.quad([(-0.48, 0.035 * s, 0.78), (-0.53, 0.045 * s, 0.78), (-0.50, 0.05 * s, 0.88), (-0.49, 0.048 * s, 0.88)], C_TAWNY)
    neck.kids.append(head)
    tail = Mesh("CoyTail")
    tail.loft([(0.41, 0, 0.56, 0.035, 0.035), (0.52, 0, 0.48, 0.06, 0.055), (0.62, 0, 0.38, 0.06, 0.055),
               (0.70, 0, 0.29, 0.035, 0.035)], lambda k, si: C_DARK if si == 2 else C_COAT)
    legs = []
    joints = {}
    for code, x_hip, x_knee, x_foot, z_hip, z_knee, r0, r1, fore in (
            ("FL", -0.30, -0.30, -0.31, 0.48, 0.25, 0.035, 0.022, True),
            ("FR", -0.30, -0.30, -0.31, 0.48, 0.25, 0.035, 0.022, True),
            ("HL", 0.30, 0.38, 0.33, 0.50, 0.24, 0.045, 0.022, False),
            ("HR", 0.30, 0.38, 0.33, 0.50, 0.24, 0.045, 0.022, False)):
        y = 0.065 if code[1] == "R" else -0.065
        name = "CoyLeg" + code
        legs.append(leg(name, (x_hip, y, z_hip), (x_knee, y, z_knee), (x_foot, y, 0.0), r0, r1, 0.017, C_TAWNY, C_DARK, 0.025))
        joints[code] = {"hip": (x_hip, y, z_hip), "knee": (x_knee, y, z_knee), "fore": fore}
    joints["neck"] = (-0.36, 0, 0.58)
    joints["tail"] = (0.41, 0, 0.56)
    return COY_MATS, [body, neck, tail] + legs, joints


# ---- southern leopard frog -------------------------------------------------------------------------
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
    out = {}
    for kind, fn, prefix in (("deer", deer, "Deer"), ("coyote", coyote, "Coy")):
        mats, tops, joints = fn()
        NAME_PREFIX[0] = prefix
        anims = leg_anims(joints)
        anims.append({"object": prefix + "Neck", "prop": "neck-deg", "factor": 1.0, "center": joints["neck"], "axis": (0, 1, 0)})
        anims.append({"object": prefix + "Tail", "prop": "tail-deg", "factor": -1.0, "center": joints["tail"], "axis": (0, 1, 0)})
        if kind == "deer":
            anims.append({"type": "select-obj", "object": "DeerAntlers", "prop": "antlers"})
        out[kind] = (write_ac(mats, tops), [t.name for t in tops], anims)
    mats, tops, joints = frog()
    NAME_PREFIX[0] = "Frog"
    out["frog"] = (write_ac(mats, tops), [t.name for t in tops], leg_anims(joints, ("HL", "HR")))
    return out
