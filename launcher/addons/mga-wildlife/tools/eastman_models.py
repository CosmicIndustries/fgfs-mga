"""Feral hog and eastern wild turkey for mga-wildlife (fgfs-mga, GPL-2.0-or-later).

Neither is in the Quaternius animal pack, so they are made here from lofted shapes, with legs jointed at
hip and knee that FlightGear rotate animations swing from properties the add-on sets (walk, trot, run),
as the frog's legs are. Sizes and colours from field-guide values (ENGINEERING ESTIMATES of a typical adult,
not measured specimens):
  feral hog         Sus scrofa: about 0.65 m at the shoulder, 1.4 m nose to rump, long snout with a flat disc,
                    small upright ears, short straight tail, coarse dark coat (black, brown or grey; the coat
                    colour is set per animal), a ridge of darker bristles along the back
  eastern wild      Meleagris gallopavo silvestris: about 0.9 m to the top of the head, 1.1 m long with the
  turkey            tail; dark bronze-brown body, wings barred white, bare blue-grey and red head, long
                    pinkish-grey legs; wings folded on the ground, spread when it flushes and flies
Authoring frame is FlightGear's (x aft, nose along -x; y right; z up), origin on the ground under the body.
"""
from __future__ import annotations

from ground_models import Mesh, write_ac, SIDES


def leg(name, hip, knee, foot, r_hip, r_knee, r_foot, coat, hoof, hoof_len=0.04, low_mat=None):
    up = Mesh(name)
    up.tube(hip, knee, r_hip, r_knee, coat)
    low = Mesh(name + "Low")
    low.tube(knee, (foot[0], foot[1], foot[2] + hoof_len), r_knee * 0.9, r_foot, coat if low_mat is None else low_mat)
    low.tube((foot[0], foot[1], foot[2] + hoof_len), foot, r_foot * 1.05, r_foot * 1.2, hoof)
    up.kids.append(low)
    return up


def leg_anims(joints, codes):
    out = []
    for code in codes:
        j = joints[code]
        out.append({"object": "Leg" + code, "prop": "leg-%s/hip-deg" % code.lower(), "factor": 1.0,
                    "center": j["hip"], "axis": (0, 1, 0)})
        out.append({"object": "Leg" + code + "Low", "prop": "leg-%s/knee-deg" % code.lower(),
                    "factor": -1.0 if j["fore"] else 1.0, "center": j["knee"], "axis": (0, 1, 0)})
    return out


# ---- feral hog -----------------------------------------------------------------------------------------
HOG_MATS = [("hog_coat", (0.12, 0.10, 0.09), 0), ("hog_ridge", (0.05, 0.05, 0.05), 0),
            ("hog_snout", (0.30, 0.24, 0.22), 0), ("hog_hoof", (0.06, 0.05, 0.05), 0)]
H_COAT, H_RIDGE, H_SNOUT, H_HOOF = range(4)


def hog():
    n = SIDES
    body = Mesh("Body")
    body.loft([(-0.48, 0, 0.50, 0.12, 0.16), (-0.38, 0, 0.52, 0.18, 0.22), (-0.15, 0, 0.50, 0.20, 0.22),
               (0.12, 0, 0.47, 0.19, 0.20), (0.36, 0, 0.47, 0.16, 0.17), (0.50, 0, 0.48, 0.09, 0.10)],
              lambda k, si: H_RIDGE if k % n == 2 else H_COAT)
    head = Mesh("Neck")      # the head turns about the shoulders (rooting, looking up)
    head.loft([(-0.44, 0, 0.53, 0.16, 0.19), (-0.56, 0, 0.49, 0.14, 0.16), (-0.68, 0, 0.42, 0.10, 0.11),
               (-0.78, 0, 0.36, 0.065, 0.065), (-0.83, 0, 0.34, 0.055, 0.055)],
              lambda k, si: H_SNOUT if si == 3 else H_COAT)
    head.f(H_SNOUT, [head.v((-0.835, 0.05, 0.34)), head.v((-0.835, 0, 0.39)), head.v((-0.835, -0.05, 0.34)), head.v((-0.835, 0, 0.29))])
    for s in (1, -1):
        head.quad([(-0.52, 0.06 * s, 0.62), (-0.57, 0.08 * s, 0.62), (-0.53, 0.09 * s, 0.72), (-0.51, 0.08 * s, 0.71)], H_COAT)
    tail = Mesh("Tail")
    tail.tube((0.50, 0, 0.50), (0.56, 0, 0.36), 0.018, 0.012, H_COAT, n=5)
    legs = []
    joints = {}
    for code, xh, xk, xf, zh, zk, r0, r1, fore in (
            ("FL", -0.33, -0.33, -0.34, 0.40, 0.20, 0.06, 0.035, True),
            ("FR", -0.33, -0.33, -0.34, 0.40, 0.20, 0.06, 0.035, True),
            ("HL", 0.32, 0.38, 0.35, 0.40, 0.21, 0.07, 0.035, False),
            ("HR", 0.32, 0.38, 0.35, 0.40, 0.21, 0.07, 0.035, False)):
        y = 0.11 if code[1] == "R" else -0.11
        legs.append(leg("Leg" + code, (xh, y, zh), (xk, y, zk), (xf, y, 0.0), r0, r1, 0.03, H_COAT, H_HOOF, 0.035))
        joints[code] = {"hip": (xh, y, zh), "knee": (xk, y, zk), "fore": fore}
    joints["neck"] = (-0.44, 0, 0.52)
    joints["tail"] = (0.50, 0, 0.50)
    return HOG_MATS, [body, head, tail] + legs, joints


# ---- eastern wild turkey ------------------------------------------------------------------------------
TK_MATS = [("tk_bronze", (0.24, 0.18, 0.12), 0), ("tk_dark", (0.10, 0.08, 0.06), 0), ("tk_bar", (0.80, 0.78, 0.72), 0),
           ("tk_head", (0.55, 0.62, 0.72), 0), ("tk_wattle", (0.72, 0.16, 0.14), 0), ("tk_leg", (0.62, 0.48, 0.46), 0),
           ("tk_tail", (0.30, 0.22, 0.14), 0), ("tk_hat", (0.05, 0.05, 0.05), 0), ("tk_buckle", (0.86, 0.72, 0.28), 0)]
T_BRONZE, T_DARK, T_BAR, T_HEAD, T_WATTLE, T_LEG, T_TAIL, T_HAT, T_BUCKLE = range(9)


def turkey():
    n = SIDES
    body = Mesh("Body")
    body.loft([(-0.22, 0, 0.58, 0.10, 0.13), (-0.14, 0, 0.56, 0.16, 0.19), (0.02, 0, 0.53, 0.17, 0.19),
               (0.16, 0, 0.54, 0.14, 0.15), (0.26, 0, 0.58, 0.07, 0.08)],
              lambda k, si: T_DARK if k % n in (5, 6, 7) else T_BRONZE)
    neck = Mesh("Neck")
    neck.loft([(-0.20, 0, 0.64, 0.06, 0.07), (-0.25, 0, 0.76, 0.035, 0.04), (-0.27, 0, 0.86, 0.03, 0.03)],
              lambda k, si: T_BRONZE if si == 0 else T_HEAD)
    head = Mesh("Head")
    head.loft([(-0.26, 0, 0.88, 0.032, 0.035), (-0.30, 0, 0.90, 0.028, 0.03), (-0.34, 0, 0.89, 0.014, 0.014)],
              lambda k, si: T_HEAD)
    head.cone((-0.34, 0, 0.89), (-0.37, 0, 0.88), 0.01, T_LEG)
    head.quad([(-0.27, -0.005, 0.86), (-0.29, -0.005, 0.86), (-0.30, 0, 0.80), (-0.28, 0, 0.80)], T_WATTLE)
    neck.kids.append(head)
    # Thanksgiving: a pilgrim hat (shown only on the day; an Easter egg, not biology)
    hat = Mesh("Hat")
    hat.tube((-0.28, 0, 0.912), (-0.28, 0, 0.917), 0.058, 0.058, T_HAT, n=10)          # brim
    hat.tube((-0.28, 0, 0.917), (-0.28, 0, 0.985), 0.032, 0.027, T_HAT, n=10)          # crown
    hat.tube((-0.28, 0, 0.918), (-0.28, 0, 0.932), 0.0325, 0.0318, T_DARK, n=10)       # band
    hat.quad([(-0.3125, -0.010, 0.919), (-0.3125, 0.010, 0.919), (-0.3122, 0.010, 0.931), (-0.3122, -0.010, 0.931)], T_BUCKLE)
    head.kids.append(hat)
    # folded wings: barred panels on the flanks
    folded = Mesh("WingsFolded")
    for s in (1, -1):
        folded.quad([(-0.12, 0.165 * s, 0.62), (0.18, 0.15 * s, 0.62), (0.22, 0.13 * s, 0.50), (-0.08, 0.16 * s, 0.48)], T_BRONZE)
        for k in range(3):
            x = 0.02 + k * 0.06
            folded.quad([(x, 0.168 * s, 0.60), (x + 0.025, 0.166 * s, 0.60), (x + 0.03, 0.15 * s, 0.50), (x + 0.005, 0.152 * s, 0.50)], T_BAR)
    spread = Mesh("WingsSpread")
    for s in (1, -1):
        spread.quad([(-0.14, 0.14 * s, 0.60), (0.10, 0.14 * s, 0.60), (0.14, 0.78 * s, 0.62), (-0.04, 0.80 * s, 0.62)], T_BRONZE)
        for k in range(4):
            y0 = 0.25 + k * 0.13
            spread.quad([(0.06, y0 * s, 0.605), (0.11, y0 * s, 0.605), (0.12, (y0 + 0.05) * s, 0.607), (0.07, (y0 + 0.05) * s, 0.607)], T_BAR)
    tail = Mesh("Tail")
    tail.quad([(0.24, -0.06, 0.60), (0.24, 0.06, 0.60), (0.50, 0.14, 0.50), (0.50, -0.14, 0.50)], T_TAIL)
    tail.quad([(0.48, -0.14, 0.505), (0.48, 0.14, 0.505), (0.505, 0.145, 0.498), (0.505, -0.145, 0.498)], T_BAR)
    legs = []
    joints = {}
    for code in ("L", "R"):
        y = 0.07 if code == "R" else -0.07
        hip, knee, foot = (0.02, y, 0.42), (0.04, y, 0.24), (0.0, y, 0.0)
        lg = leg("Leg" + code, hip, knee, foot, 0.028, 0.018, 0.012, T_BRONZE, T_LEG, 0.02, T_LEG)
        lg.kids[0].tube((0.0, y, 0.01), (-0.09, y, 0.0), 0.008, 0.006, T_LEG, n=4)     # toes
        legs.append(lg)
        joints[code] = {"hip": hip, "knee": knee, "fore": False}
    joints["neck"] = (-0.20, 0, 0.62)
    return TK_MATS, [body, neck, folded, spread, tail] + legs, joints


def build_all():
    out = {}
    mats, tops, j = hog()
    anims = leg_anims(j, ("FL", "FR", "HL", "HR"))
    anims.append({"object": "Neck", "prop": "neck-deg", "factor": 1.0, "center": j["neck"], "axis": (0, 1, 0)})
    anims.append({"type": "material", "objects": ["Body", "Neck", "Tail", "LegFL", "LegFR", "LegHL", "LegHR",
                                                  "LegFLLow", "LegFRLow", "LegHLLow", "LegHRLow"], "prop": "coat"})
    out["hog"] = (write_ac(mats, tops), [t.name for t in tops], anims)
    mats, tops, j = turkey()
    anims = leg_anims(j, ("L", "R"))
    anims.append({"object": "Neck", "prop": "neck-deg", "factor": 1.0, "center": j["neck"], "axis": (0, 1, 0)})
    anims.append({"type": "select-obj", "object": "WingsSpread", "prop": "flying"})
    anims.append({"type": "select-not", "object": "WingsFolded", "prop": "flying"})
    anims.append({"type": "select-obj", "object": "Hat", "prop": "hat"})
    out["turkey"] = (write_ac(mats, tops), [t.name for t in tops], anims)
    return out
