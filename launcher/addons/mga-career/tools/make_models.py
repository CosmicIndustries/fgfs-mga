#!/usr/bin/env python3
"""Write the mga-career models (AC3D) from simple boxes: the box Bigfoot (bigfoot-box.ac, the
fallback; the realistic one, bigfoot.ac, comes from make_bigfoot_blender.py), a T-hangar and a house.

All three are original, made here from boxes and prisms. GPL-2.0-or-later (fgfs-mga).
    python3 tools/make_models.py [OUT_DIR]     (default: ../Models next to this file)
AC3D is Y-up; FlightGear turns it Z-up when it loads the file. -X is the model's front, as for
FlightGear aircraft, so a heading points the face that way.
"""
import os
import sys

MATS = {
    # reddish brown, light enough that his shaded side still reads brown under ALS (0.23/0.15/0.09
    # came out black on the board with the sun behind him)
    "fur":    (0.50, 0.33, 0.20),
    "fur2":   (0.40, 0.26, 0.16),
    "face":   (0.62, 0.48, 0.38),
    "eye":    (0.05, 0.04, 0.03),
    "metal":  (0.72, 0.74, 0.76),
    "door":   (0.55, 0.57, 0.60),
    "roofm":  (0.47, 0.49, 0.52),
    "wall":   (0.86, 0.83, 0.74),
    "roof":   (0.30, 0.22, 0.18),
    "trim":   (0.95, 0.95, 0.93),
    "window": (0.25, 0.33, 0.40),
    "slab":   (0.62, 0.62, 0.60),
}


class Model:
    def __init__(self):
        self.objs = []
        self.mats = list(MATS)

    def poly(self, name, mat, verts, faces):
        self.objs.append((name, self.mats.index(mat), verts, faces))

    def box(self, name, mat, x0, x1, y0, y1, z0, z1):
        v = [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1),
             (x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)]
        # counter-clockwise seen from outside
        f = [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (2, 6, 7, 3), (1, 5, 6, 2), (0, 3, 7, 4)]
        self.poly(name, mat, v, f)

    def gable(self, name, mat, x0, x1, y0, y1, z0, z1):
        """A roof prism over x0..x1, z0..z1: eaves at y0, ridge at y1 along X."""
        zm = (z0 + z1) / 2
        v = [(x0, y0, z0), (x1, y0, z0), (x1, y1, zm), (x0, y1, zm), (x0, y0, z1), (x1, y0, z1)]
        f = [(0, 3, 2, 1), (4, 5, 2, 3), (0, 1, 5, 4), (0, 4, 3), (1, 2, 5)]
        self.poly(name, mat, v, f)

    def write(self, path):
        out = ["AC3Db"]
        for m in self.mats:
            r, g, b = MATS[m]
            out.append(f'MATERIAL "{m}" rgb {r:.3f} {g:.3f} {b:.3f}  amb {r:.3f} {g:.3f} {b:.3f}  '
                       'emis 0 0 0  spec 0.05 0.05 0.05  shi 8  trans 0')
        out.append("OBJECT world")
        out.append(f"kids {len(self.objs)}")
        for name, mi, verts, faces in self.objs:
            out += ["OBJECT poly", f'name "{name}"', "crease 30", f"numvert {len(verts)}"]
            out += [f"{x:.3f} {y:.3f} {z:.3f}" for x, y, z in verts]
            out.append(f"numsurf {len(faces)}")
            for fc in faces:
                out += ["SURF 0x10", f"mat {mi}", f"refs {len(fc)}"]
                out += [f"{i} 0 0" for i in fc]
            out.append("kids 0")
        with open(path, "w", encoding="ascii") as fh:
            fh.write("\n".join(out) + "\n")


def bigfoot():
    """2.7 m (about 9 ft) tall, a long stride, arms past the knees."""
    m = Model()
    m.box("leg-l", "fur2", -0.25, 0.20, 0.00, 1.15, 0.08, 0.42)
    m.box("leg-r", "fur2", -0.05, 0.40, 0.00, 1.15, -0.42, -0.08)   # mid-stride
    m.box("foot-l", "fur2", -0.45, 0.20, 0.00, 0.12, 0.08, 0.42)
    m.box("foot-r", "fur2", -0.25, 0.40, 0.00, 0.12, -0.42, -0.08)
    m.box("hips", "fur", -0.30, 0.30, 1.05, 1.40, -0.48, 0.48)
    m.box("torso", "fur", -0.38, 0.32, 1.35, 2.25, -0.62, 0.62)
    m.box("shoulders", "fur", -0.34, 0.30, 2.15, 2.38, -0.70, 0.70)
    m.box("arm-l", "fur", -0.40, 0.00, 0.85, 2.30, 0.62, 0.86)
    m.box("arm-r", "fur", -0.05, 0.35, 0.85, 2.30, -0.86, -0.62)
    m.box("head", "fur", -0.34, 0.12, 2.30, 2.70, -0.24, 0.24)
    m.box("crest", "fur2", -0.20, 0.16, 2.62, 2.78, -0.14, 0.14)
    m.box("face", "face", -0.40, -0.30, 2.34, 2.58, -0.17, 0.17)
    m.box("eye-l", "eye", -0.42, -0.39, 2.50, 2.54, 0.05, 0.11)
    m.box("eye-r", "eye", -0.42, -0.39, 2.50, 2.54, -0.11, -0.05)
    return m


def hangar():
    """A single T-hangar unit, 13 m wide door side, 10 m deep, 4.6 m at the eaves."""
    m = Model()
    m.box("slab", "slab", -1.5, 10.0, 0.00, 0.10, -7.0, 7.0)
    m.box("walls", "metal", 0.0, 10.0, 0.10, 4.6, -6.5, 6.5)
    m.gable("roof", "roofm", -0.3, 10.3, 4.6, 5.6, -6.8, 6.8)
    m.box("door", "door", -0.06, 0.0, 0.10, 4.2, -6.0, 6.0)
    m.box("door-rail", "trim", -0.10, 0.0, 4.2, 4.35, -6.3, 6.3)
    return m


def house():
    """A one-storey house, 12 m by 9 m, gable roof, with a room inside: an open front door (-X side),
    a floor and a ceiling. Your career photos hang inside on the back wall; that gallery is a
    separate model the add-on writes from your own photos (Nasal/career.nas, writeGallery)."""
    m = Model()
    t = 0.2                                     # wall thickness
    m.box("floor", "slab", 0.0, 9.0, 0.0, 0.05, -6.0, 6.0)
    m.box("wall-back", "wall", 9.0 - t, 9.0, 0.0, 3.0, -6.0, 6.0)
    m.box("wall-left", "wall", 0.0, 9.0, 0.0, 3.0, 6.0 - t, 6.0)
    m.box("wall-right", "wall", 0.0, 9.0, 0.0, 3.0, -6.0, -6.0 + t)
    # front wall with a doorway 1.0 m wide and 2.2 m high in the middle
    m.box("wall-front-l", "wall", 0.0, t, 0.0, 3.0, 0.5, 6.0)
    m.box("wall-front-r", "wall", 0.0, t, 0.0, 3.0, -6.0, -0.5)
    m.box("wall-front-top", "wall", 0.0, t, 2.2, 3.0, -0.5, 0.5)
    m.box("ceiling", "trim", 0.0, 9.0, 2.95, 3.0, -6.0, 6.0)
    m.gable("roof", "roof", -0.5, 9.5, 3.0, 5.2, -6.5, 6.5)
    m.box("porch", "slab", -2.0, 0.0, 0.0, 0.2, -2.0, 2.0)
    m.box("door", "roof", t, t + 0.95, 0.05, 2.15, 0.5, 0.55)   # swung open, inside
    for i, z in enumerate((-4.2, -2.4, 2.4, 4.2)):
        m.box(f"window-{i}", "window", -0.04, 0.0, 1.0, 2.1, z - 0.6, z + 0.6)
        m.box(f"sill-{i}", "trim", -0.10, 0.0, 0.92, 1.0, z - 0.7, z + 0.7)
    return m


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Models")
    os.makedirs(out, exist_ok=True)
    for name, fn in (("bigfoot-box", bigfoot), ("hangar", hangar), ("house", house)):
        p = os.path.join(out, name + ".ac")
        fn().write(p)
        print(p)


if __name__ == "__main__":
    main()
