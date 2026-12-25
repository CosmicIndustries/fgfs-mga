"""Bottlenose dolphin and great whale for mga-wildlife (fgfs-mga, GPL-2.0-or-later).

From Quaternius' "Animated Fish Pack" (CC0 1.0, https://quaternius.com/packs/animatedfish.html): its Dolphin and
Whale OBJ files, scaled to real lengths and turned into FlightGear's model frame. The pack's swimming animations
are not used: from the air what shows is the animal rolling up to breathe, which the add-on draws by moving the
whole animal (Nasal/marine.nas). The OBJ sources are not in the repository (pass --src DIR); the made models are.
  dolphin  Tamanend's bottlenose dolphin (Tursiops erebennus) and the offshore common bottlenose dolphin:
           about 2.5 m long, grey back, paler belly
  whale    the pack's whale, a humpback's shape (long flippers); coloured per species by the add-on and sized
           by `scale` (humpback 14 m, North Atlantic right whale 15 m, a calf 4.5 m). A right whale has no
           dorsal fin and shorter flippers than this shape: drawn with it, it is close, not exact.
           "Blow": the spout of breath a whale makes on surfacing (a humpback's about 3 m, a right whale's
           V-shaped, about 5 m), shown from the `blow` property.
Frame: FlightGear's (x aft, nose along -x; y right; z up), origin at the middle of the body at its widest.
"""
from __future__ import annotations

import math
from pathlib import Path

from ground_models import Mesh, write_ac

LENGTH_M = {"dolphin": 2.5, "whale": 10.0}     # the whale is drawn 10 m long and scaled per animal by `scale`


def read_obj(path: Path):
    verts, faces, cur = [], [], None
    for line in path.read_text().splitlines():
        s = line.split()
        if not s:
            continue
        if s[0] == "v":
            x, y, z = map(float, s[1:4])
            verts.append((-z, -x, y))          # OBJ (x left of the animal, y up, z to the nose) -> FG
        elif s[0] == "usemtl":
            cur = s[1]
        elif s[0] == "f":
            faces.append((cur, [int(t.split("/")[0]) - 1 for t in s[1:]]))
    return verts, faces


def mesh_from_obj(path: Path, length_m: float, names: dict) -> list[Mesh]:
    verts, faces = read_obj(path)
    xs = [v[0] for v in verts]
    k = length_m / (max(xs) - min(xs))
    cx = (max(xs) + min(xs)) / 2
    # middle of the body: the height range at the middle third of the length (fins and flukes left out)
    mid = [v for v in verts if abs(v[0] - cx) < (max(xs) - min(xs)) / 6]
    cz = (max(v[2] for v in mid) + min(v[2] for v in mid)) / 2
    meshes = {}
    for mat, idx in faces:
        name, mi = names[mat]
        m = meshes.get(name)
        if m is None:
            m = meshes[name] = Mesh(name)
            m.remap = {}
        out = []
        for i in idx:
            if i not in m.remap:
                x, y, z = verts[i]
                m.remap[i] = m.v(((x - cx) * k, y * k, (z - cz) * k))
            out.append(m.remap[i])
        m.f(mi, out)
    return list(meshes.values())


def blow(height: float) -> Mesh:
    """A whale's blow over its blowhole: a soft column widening upward (two crossed fans, see-through)."""
    m = Mesh("Blow")
    n = 10
    base = (-0.30 * LENGTH_M["whale"], 0.0, 0.25)
    rings = []
    for t, r in ((0.0, 0.05), (0.3, 0.22), (0.65, 0.6), (0.9, 0.85), (1.0, 0.45)):
        ring = []
        for j in range(n):
            a = 2 * math.pi * j / n
            ring.append(m.v((base[0] + r * math.cos(a), r * math.sin(a), base[2] + t * height)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for j in range(n):
            j2 = (j + 1) % n
            m.f(2, [a[j], a[j2], b[j2], b[j]])
    m.f(2, list(rings[-1]))
    return m


FILES = {"dolphin": "bottlenose-dolphin.ac", "whale": "great-whale.ac"}
NAMES = {"dolphin": ["Back", "Belly"], "whale": ["Back", "Belly", "Blow"]}
ANIMS = {"dolphin": [], "whale": [{"type": "material", "objects": ["Back"], "prop": "coat"},
                                  {"type": "material", "objects": ["Belly"], "prop": "coat2"},
                                  {"type": "select-obj", "object": "Blow", "prop": "blow"},
                                  {"type": "scale", "prop": "scale"}]}


def build_all(src: Path):
    out = {}
    mats = [("dolphin_back", (0.36, 0.38, 0.40), 0), ("dolphin_belly", (0.70, 0.71, 0.72), 0)]
    tops = mesh_from_obj(src / "Dolphin.obj", LENGTH_M["dolphin"], {"Top": ("Back", 0), "Bottom": ("Belly", 1)})
    out["dolphin"] = (write_ac(mats, tops), [t.name for t in tops], [])
    mats = [("whale_back", (0.10, 0.10, 0.11), 0), ("whale_belly", (0.80, 0.80, 0.80), 0),
            ("whale_blow", (0.95, 0.96, 0.97), 0.55)]
    tops = mesh_from_obj(src / "Whale.obj", LENGTH_M["whale"], {"Top": ("Back", 0), "Bottom": ("Belly", 1)})
    tops.append(blow(4.0))
    anims = [{"type": "material", "objects": ["Back"], "prop": "coat"},
             {"type": "material", "objects": ["Belly"], "prop": "coat2"},
             {"type": "select-obj", "object": "Blow", "prop": "blow"},
             {"type": "scale", "prop": "scale"}]
    out["whale"] = (write_ac(mats, tops), [t.name for t in tops], anims)
    return out


def main():
    import argparse
    p = argparse.ArgumentParser(description="Make the dolphin and whale models from Quaternius' Animated Fish Pack OBJ files.")
    p.add_argument("--src", required=True, type=Path, help="folder holding Dolphin.obj and Whale.obj")
    a = p.parse_args()
    out_dir = Path(__file__).resolve().parent.parent / "Models"
    for kind, (ac, names, anims) in build_all(a.src).items():
        assert names == NAMES[kind] and anims == ANIMS[kind], kind
        (out_dir / FILES[kind]).write_text(ac)
        print("wrote", FILES[kind])


if __name__ == "__main__":
    main()
