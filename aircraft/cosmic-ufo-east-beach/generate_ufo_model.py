#!/usr/bin/env python3
"""Cosmic UFO hull (East Beach craft), generated 2026-12-24.

Builds cosmic-ufo.ac in FlightGear model axes (x aft, y right, z up, metres)
using ../fleet-round/src/fleetlib.py's primitives, reused rather than changed.

Proportions are carried over directly from the interactive Three.js
reconstruction (east-beach-illustration.html, CosmicIndustries/Patents repo):
  base    rounded bowl underside, full hull width, about 1/3 the midsection
          height (witness account: "cut tree stump", not a sharpened point)
  midsection
          tallest section, the full hull radius, wrapped in the witness's
          described band of curved opalescent windows
  deck    small inset walkway at the top, 1-2 ft tall, with a rail

Scale: the Three.js scene calibrated the craft to "slightly bigger than three
stacked witness figures" (CRAFT_SCALE = 2.4x a witness figure modeled at 2.18
scene units tall). Taking that witness figure as an average adult (1.8 m)
gives this script's SCALE_M, so the hull here keeps the same calibrated
real-world size without re-deriving it from scratch.

Usage: generate_ufo_model.py OUTDIR
"""
import math, os, re, sys

AIRCRAFT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(AIRCRAFT_DIR), "fleet-round", "src"))
import fleetlib as gm

# ---- scale: Three.js scene units -> metres, via the witness-figure calibration ----
THREEJS_CRAFT_SCALE = 2.4
WITNESS_HEIGHT_SCENE_UNITS = 2.18
WITNESS_HEIGHT_M = 1.8  # average adult, matching the Three.js witness figure
SCALE_M = THREEJS_CRAFT_SCALE * (WITNESS_HEIGHT_M / WITNESS_HEIGHT_SCENE_UNITS)

# ---- hull profile, in Three.js local craft units (pre-scale) ----
HULL_R = 2.3
MID_H = 3.4 * (4 / 6) - 0.77       # ~1.497, same formula as the Three.js build
DOME_H = 1.13                       # rounded-bottom bowl depth
DECK_H = 0.45
DECK_TOP_R = 1.9

gm.MATERIALS = [
    # name, rgb, amb, emis, spec, shi, trans
    ("definitely_not_a_weather_balloon", (0.78, 0.82, 0.84), 0.30, 0.0, 0.55, 55, 0.0),  # 0 hull
    ("opalescent_window_band", (0.58, 0.74, 0.86), 0.25, 0.35, 0.70, 70, 0.30),           # 1 midsection glass
    ("rail_metal", (0.16, 0.17, 0.18), 0.20, 0.0, 0.35, 30, 0.0),                         # 2 deck rail/mullions
    ("tiny_tribute_for_luck", (0.75, 0.35, 0.10), 0.30, 0.10, 0.60, 40, 0.0),              # 3 easter egg
]
HULL, WINDOW, RAIL, EGG = range(4)


def ring_z(cx, cy, z, r, n=28):
    return [(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n), z)
            for i in range(n)]


def rev_z(obj, stations, mat, cap_start=False, cap_end=False, cx=0.0, cy=0.0, n=28):
    """Body of revolution about the vertical (z) axis. stations: (z, r), top to bottom."""
    gm.loft(obj, [ring_z(cx, cy, z, max(r, 1e-4), n) for z, r in stations], mat,
            cap_start=cap_start, cap_end=cap_end)


def hull():
    s = SCALE_M
    objs = []

    # deck: small inset walkway at the top, flat floor capped, tapering down to
    # the midsection's full radius (top to bottom, matching this codebase's
    # existing station convention in gen_formation_addons.py)
    deck = gm.Obj("deck")
    rev_z(deck, [(s * (MID_H + DECK_H), s * DECK_TOP_R), (s * MID_H, s * HULL_R)],
          HULL, cap_start=True, cap_end=False)
    objs.append(deck)

    # midsection: full hull radius, tallest section, the opalescent window band
    mid = gm.Obj("midsection_windows")
    rev_z(mid, [(s * MID_H, s * HULL_R), (0.0, s * HULL_R)], WINDOW)
    objs.append(mid)

    # base: rounded bowl underside, full width at the rim, about 1/3 the
    # midsection's height - traced as a quarter-circle arc down to the point
    dome_stations = []
    for i in range(9):
        t = i / 8.0
        theta = math.pi / 2 + t * (math.pi / 2)
        dome_stations.append((DOME_H * math.cos(theta) * s, HULL_R * math.sin(theta) * s))
    base = gm.Obj("base")
    rev_z(base, dome_stations, HULL, cap_start=False, cap_end=True)
    objs.append(base)

    # window mullions: 16 ribs around the midsection, matching the Three.js panel count
    mullions = gm.Obj("window_mullions")
    for i in range(16):
        a = 2 * math.pi * i / 16
        r = (HULL_R + 0.02) * s
        x, y = r * math.cos(a), r * math.sin(a)
        gm.cylinder(mullions, (x, y, 0.0), (x, y, s * MID_H), 0.03 * s, RAIL, n=6)
    objs.append(mullions)

    # deck rail: a ring of posts at the deck's edge with a rail bar between them
    rail_h = 0.3 * s
    rail_r = DECK_TOP_R * s
    deck_top_z = s * (MID_H + DECK_H)
    posts = [(rail_r * math.cos(2 * math.pi * i / 10), rail_r * math.sin(2 * math.pi * i / 10))
             for i in range(10)]
    rail = gm.Obj("deck_rail")
    for x, y in posts:
        gm.cylinder(rail, (x, y, deck_top_z), (x, y, deck_top_z + rail_h), 0.015 * s, RAIL, n=6)
    for (x0, y0), (x1, y1) in zip(posts, posts[1:] + posts[:1]):
        gm.cylinder(rail, (x0, y0, deck_top_z + rail_h), (x1, y1, deck_top_z + rail_h),
                    0.012 * s, RAIL, n=6)
    objs.append(rail)

    # easter egg: a tiny streamlined shape, for luck - tucked just inside the
    # base rim where only someone flying belly-up directly underneath would
    # ever see it. Purely cosmetic; it carries no weight and does nothing.
    egg = gm.Obj("tiny_tribute")
    egg_z = -0.06 * s
    egg_r = 0.9 * HULL_R * s
    gm.body_of_revolution(
        egg,
        [(egg_r - 0.14 * s, egg_z, 0.0, 0.0), (egg_r - 0.10 * s, egg_z, 0.03 * s, 0.03 * s),
         (egg_r - 0.04 * s, egg_z, 0.035 * s, 0.02 * s), (egg_r + 0.02 * s, egg_z, 0.012 * s, 0.012 * s)],
        EGG, n=10,
    )
    objs.append(egg)

    return objs


def main():
    raw_out = sys.argv[1] if len(sys.argv) > 1 else "."
    if not re.fullmatch(r"[\w.][\w./-]*", raw_out) or ".." in raw_out.split("/"):
        raise ValueError("output directory argument contains disallowed characters or '..'")
    base = os.path.realpath(os.getcwd())
    out = os.path.realpath(raw_out)
    if os.path.commonpath([base, out]) != base:
        raise ValueError("output directory must be within the current working directory")
    os.makedirs(out, exist_ok=True)
    objs = hull()
    gm.write_ac(os.path.join(out, "cosmic-ufo.ac"), objs)
    print("hull height %.2f m, hull diameter %.2f m" % (
        (MID_H + DECK_H + DOME_H) * SCALE_M, 2 * HULL_R * SCALE_M))
    print("SCALE_M = %.6f (m per Three.js scene unit)" % SCALE_M)


if __name__ == "__main__":
    main()
