"""Turkey vulture and black vulture for mga-wildlife (fgfs-mga, GPL-2.0-or-later).

Soaring birds hold their wings still nearly all the time, so these are simple lofted bodies with flat
wings that FlightGear rotate animations can flap (`flap-deg`). Sizes and markings from field-guide
values (ENGINEERING ESTIMATES of an average bird, not measured specimens):
  turkey vulture  Cathartes aura: about 0.7 m long, 1.7 m span; wings held in a shallow V (about 15
                  degrees); blackish-brown, the flight feathers silvery underneath (the two-tone underwing
                  seen from below); long tail; small bare red head
  black vulture   Coragyps atratus: about 0.6 m long, 1.5 m span; broad wings held nearly flat; black,
                  with a white patch at the base of the outer primaries; short square tail; bare grey head
Authoring frame is FlightGear's (x aft, nose along -x; y right; z up), origin at the body centre.
"""
from __future__ import annotations

import math

from ground_models import Mesh, write_ac

MATS = {
    "tv": [("tv_dark", (0.14, 0.11, 0.09), 0), ("tv_silver", (0.56, 0.55, 0.53), 0), ("tv_head", (0.66, 0.24, 0.20), 0),
           ("tv_bill", (0.88, 0.84, 0.74), 0)],
    "bv": [("bv_black", (0.07, 0.07, 0.07), 0), ("bv_white", (0.86, 0.86, 0.84), 0), ("bv_head", (0.32, 0.31, 0.30), 0),
           ("bv_bill", (0.70, 0.68, 0.62), 0)],
}
DARK, LIGHT, HEAD, BILL = range(4)


def wing(name, side, span, root_y, chord_root, chord_tip, x_le, dihedral_deg, sweep, light_from, light_patch=None,
         fingers=5):
    """One wing as two thin panels (top dark, underside with the light feathers). side +1 right, -1 left.
    light_from: share of the chord (from the leading edge) where the light underside starts (two-tone), or None.
    light_patch: (y0, y1) share of the half-span where a light patch runs through both panels (black vulture)."""
    m = Mesh(name)                  # upper surface, seen from above only
    u = Mesh(name + "Under")        # lower surface, seen from below only (no flicker between the two far off)
    m.single_sided = u.single_sided = True
    m.kids.append(u)
    tan_d = math.tan(math.radians(dihedral_deg))
    n = 6
    half = span / 2 - root_y
    sec = []
    for k in range(n + 1):
        s = k / n
        y = root_y + s * half * 0.82          # the last 18% is the spread primaries ("fingers")
        c = chord_root + (chord_tip - chord_root) * s
        xl = x_le + sweep * s
        z = (y - root_y) * tan_d
        sec.append((y, xl, c, z, s))
    for k in range(n):
        y0, xl0, c0, z0, s0 = sec[k]
        y1, xl1, c1, z1, s1 = sec[k + 1]
        patch = light_patch is not None and light_patch[0] <= (s0 + s1) / 2 * 0.82 <= light_patch[1]
        for under in (0, 1):
            dz = -0.004 if under else 0.0
            mesh = u if under else m
            if under and light_from is not None:
                xa0 = xl0 + c0 * light_from; xa1 = xl1 + c1 * light_from
                face(mesh, [(xl0, side * y0, z0 + dz), (xl1, side * y1, z1 + dz), (xa1, side * y1, z1 + dz), (xa0, side * y0, z0 + dz)], DARK, under)
                face(mesh, [(xa0, side * y0, z0 + dz), (xa1, side * y1, z1 + dz), (xl1 + c1, side * y1, z1 + dz), (xl0 + c0, side * y0, z0 + dz)], LIGHT, under)
            else:
                mat = LIGHT if patch else DARK
                face(mesh, [(xl0, side * y0, z0 + dz), (xl1, side * y1, z1 + dz), (xl1 + c1, side * y1, z1 + dz), (xl0 + c0, side * y0, z0 + dz)], mat, under)
    # spread primaries at the tip
    y0, xl0, c0, z0, _ = sec[-1]
    tip_len = half * 0.18 + 0.05
    for f in range(fingers):
        fx = xl0 + c0 * (0.08 + 0.84 * f / max(1, fingers - 1))
        w = c0 / fingers * 0.7
        spread = math.radians(-12 + 24 * f / max(1, fingers - 1))
        tx = fx + math.sin(spread) * tip_len
        ty = y0 + math.cos(spread) * tip_len
        tz = z0 + tip_len * tan_d
        for under in (0, 1):
            dz = -0.004 if under else 0.0
            mat = LIGHT if (under and light_from is not None) or (light_patch is not None and light_patch[1] >= 0.82) else DARK
            face(u if under else m, [(fx - w / 2, side * y0, z0 + dz), (fx + w / 2, side * y0, z0 + dz),
                                     (tx + w / 4, side * ty, tz + dz), (tx - w / 4, side * ty, tz + dz)], mat, under)
    return m


def face(mesh, pts, mat, under):
    """Add a quad facing up (or down for the underside), whatever order the corners came in."""
    a, b, c = pts[0], pts[1], pts[2]
    nz = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    # FlightGear's frame (x aft, y right, z up) is right-handed, and the AC file's (x, z, -y) is a rotation of
    # it, so a face counter-clockwise from above (nz > 0) is a front face seen from above in the file too.
    if (nz < 0) != bool(under):
        pts = list(reversed(pts))
    mesh.quad(pts, mat)


def vulture(kind):
    if kind == "tv":
        L, span, dih, tail_len, tail_w, chord_r, chord_t = 0.70, 1.72, 15.0, 0.28, 0.20, 0.34, 0.24
        light_from, patch = 0.48, None
    else:
        L, span, dih, tail_len, tail_w, chord_r, chord_t = 0.60, 1.50, 3.0, 0.15, 0.22, 0.38, 0.30
        light_from, patch = None, (0.62, 0.95)
    body = Mesh("Body")
    r = 0.075 if kind == "tv" else 0.085
    st = [(-0.22, 0, 0.02, r * 0.55, r * 0.55), (-0.15, 0, 0.0, r * 0.95, r * 0.9), (0.0, 0, 0.0, r, r),
          (0.14, 0, 0.0, r * 0.85, r * 0.75), (0.22, 0, 0.01, r * 0.5, r * 0.4)]
    body.loft(st, lambda k, s: DARK)
    # bare head and bill
    hx = -0.22 - (0.10 if kind == "tv" else 0.09)
    body.loft([(-0.23, 0, 0.02, r * 0.42, r * 0.42), (hx + 0.02, 0, 0.0, r * 0.36, r * 0.4),
               (hx, 0, -0.005, r * 0.22, r * 0.24)], lambda k, s: HEAD)
    body.cone((hx + 0.005, 0, -0.005), (hx - 0.045, 0, -0.02), 0.012, BILL)
    # tail: a flat fan
    t0 = 0.20
    tail = [(t0, -0.05, 0.01), (t0, 0.05, 0.01), (t0 + tail_len, tail_w / 2, 0.015), (t0 + tail_len, -tail_w / 2, 0.015)]
    body.quad(tail, DARK)
    wl = wing("WingL", -1, span, 0.06, chord_r, chord_t, -0.12, dih, 0.04, light_from, patch)
    wr = wing("WingR", +1, span, 0.06, chord_r, chord_t, -0.12, dih, 0.04, light_from, patch)
    return MATS[kind], [body, wl, wr]


def build_all():
    """kind -> (AC text, top object names, animations)."""
    out = {}
    for kind, name in (("tvulture", "tv"), ("bvulture", "bv")):
        mats, tops = vulture(name)
        anims = [{"type": "scale", "prop": "eye-scale"},
                 {"object": "WingL", "prop": "flap-deg", "factor": -1.0, "center": (0, -0.06, 0), "axis": (1, 0, 0)},
                 {"object": "WingR", "prop": "flap-deg", "factor": 1.0, "center": (0, 0.06, 0), "axis": (1, 0, 0)}]
        out[kind] = (write_ac(mats, tops), [t.name for t in tops], anims)
    return out
