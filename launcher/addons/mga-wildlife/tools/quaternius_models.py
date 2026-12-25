#!/usr/bin/env python3
"""Bake Quaternius' CC0 animated animals (glTF) into FlightGear AC3D frames.

FlightGear has no skinned-mesh animation, so each animation is posed here at a few moments and every pose is
stored as its own object; the slot XML shows one at a time (`slot/frame`), and Nasal/ground.nas picks the frame
from what the animal is doing and how fast it moves.

  python3 tools/quaternius_models.py --src DIR   # DIR holds Deer.gltf, Stag.gltf and Wolf.gltf
                                                   # (Quaternius "Ultimate Animated Animal Pack", CC0 1.0,
                                                   # https://quaternius.com/packs/ultimateanimatedanimals.html)

Writes Models/white-tailed-deer.ac (does from Deer, bucks from Stag) and Models/coyote.ac (Wolf, scaled to a
coyote and coloured like one). The glTF files are not kept in the repository; the baked models are.
Frame layout (same in every model, and in ground.nas):
  0 idle | 1-9 eating loop | 10-17 walk | 18-25 gallop | 26-31 jump
"""
import argparse, base64, json, math, sys
from pathlib import Path
import numpy as np

OUT = Path(__file__).resolve().parent.parent / "Models"
CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
EAT_T = [0.0, 0.35, 0.7, 1.2, 2.4, 3.6, 4.6, 4.85, 5.2]   # seconds into the deer's 6 s eating loop
N_WALK, N_GALLOP, N_JUMP = 8, 8, 6
class Model:
    def __init__(self, path):
        g = self.g = json.load(open(path))
        self.buf = [base64.b64decode(b["uri"].split(",", 1)[1]) for b in g["buffers"]]
        n = g["nodes"]
        self.parent = {}
        for i, nd in enumerate(n):
            for c in nd.get("children", []): self.parent[c] = i
        self.anims = {a["name"]: a for a in g.get("animations", [])}

    def acc(self, i):
        a = self.g["accessors"][i]; bv = self.g["bufferViews"][a["bufferView"]]
        dt = CT[a["componentType"]]; nc = NC[a["type"]]
        off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = bv.get("byteStride")
        isz = np.dtype(dt).itemsize * nc
        raw = self.buf[bv["buffer"]]
        if stride and stride != isz:
            arr = np.stack([np.frombuffer(raw, dt, nc, off + k * stride) for k in range(a["count"])])
        else:
            arr = np.frombuffer(raw, dt, a["count"] * nc, off).reshape(a["count"], nc)
        if a.get("normalized"):
            arr = arr.astype(np.float64) / np.iinfo(dt).max
        return arr.astype(np.float64) if dt == np.float32 else arr

    def duration(self, name):
        a = self.anims[name]
        return max(self.g["accessors"][s["input"]]["max"][0] for s in a["samplers"])

    def local_trs(self, name, t):
        trs = {}
        for i, nd in enumerate(self.g["nodes"]):
            trs[i] = [np.array(nd.get("translation", [0, 0, 0]), float),
                      np.array(nd.get("rotation", [0, 0, 0, 1]), float),
                      np.array(nd.get("scale", [1, 1, 1]), float)]
        if name:
            a = self.anims[name]
            for ch in a["channels"]:
                s = a["samplers"][ch["sampler"]]; tn = ch["target"]["node"]; p = ch["target"]["path"]
                ts = self.acc(s["input"])[:, 0]; vs = self.acc(s["output"])
                if p == "weights": continue
                if t <= ts[0]: v = vs[0]
                elif t >= ts[-1]: v = vs[len(ts) - 1]
                else:
                    k = np.searchsorted(ts, t) - 1; f = (t - ts[k]) / (ts[k + 1] - ts[k])
                    if s.get("interpolation") == "STEP": v = vs[k]
                    elif p == "rotation": v = slerp(vs[k], vs[k + 1], f)
                    else: v = vs[k] * (1 - f) + vs[k + 1] * f
                trs[tn][{"translation": 0, "rotation": 1, "scale": 2}[p]] = np.array(v, float)
        return trs

    def globals(self, name, t):
        trs = self.local_trs(name, t); G = {}
        def gm(i):
            if i in G: return G[i]
            nd = self.g["nodes"][i]
            if "matrix" in nd and not name:
                L = np.array(nd["matrix"]).reshape(4, 4).T
            else:
                L = compose(*trs[i])
            G[i] = (gm(self.parent[i]) @ L) if i in self.parent else L
            return G[i]
        for i in range(len(self.g["nodes"])): gm(i)
        return G

    def triangles(self, name, t):
        """[(material_index, Nx3 verts, Mx3 tri indices)] in glTF scene space."""
        G = self.globals(name, t); out = []
        for ni, nd in enumerate(self.g["nodes"]):
            if "mesh" not in nd: continue
            skin = self.g["skins"][nd["skin"]] if "skin" in nd else None
            if skin:
                J = [G[j] for j in skin["joints"]]
                IBM = self.acc(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
                JM = np.array([J[k] @ IBM[k] for k in range(len(J))])
            for p in self.g["meshes"][nd["mesh"]]["primitives"]:
                P = self.acc(p["attributes"]["POSITION"]); idx = self.acc(p["indices"]).reshape(-1, 3).astype(int)
                Ph = np.c_[P, np.ones(len(P))]
                if skin and "JOINTS_0" in p["attributes"]:
                    jo = self.acc(p["attributes"]["JOINTS_0"]).astype(int); w = self.acc(p["attributes"]["WEIGHTS_0"]).astype(float)
                    w = w / np.maximum(w.sum(1, keepdims=True), 1e-9)
                    M = np.einsum("vk,vkij->vij", w, JM[jo])
                    V = np.einsum("vij,vj->vi", M, Ph)[:, :3]
                else:
                    V = (G[ni] @ Ph.T).T[:, :3]
                out.append((p.get("material", 0), V, idx))
        return out

def slerp(a, b, f):
    a = np.array(a, float); b = np.array(b, float); d = np.dot(a, b)
    if d < 0: b = -b; d = -d
    if d > 0.9995: r = a + f * (b - a); return r / np.linalg.norm(r)
    th = math.acos(d); s = math.sin(th)
    return (math.sin((1 - f) * th) * a + math.sin(f * th) * b) / s

def compose(t, q, s):
    x, y, z, w = q
    R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    M = np.eye(4); M[:3, :3] = R * s; M[:3, 3] = t
    return M


def srgb(x):
    return 1.055 * x ** (1 / 2.4) - 0.055 if x > 0.0031308 else 12.92 * x


def frame_list(m, eat_scale):
    """[(frame name, animation, time)] in the fixed layout."""
    out = [("0", "Idle", 0.0)]
    out += [(str(1 + k), "Eating", t * eat_scale) for k, t in enumerate(EAT_T)]
    for base, anim, n in ((10, "Walk", N_WALK), (18, "Gallop", N_GALLOP), (26, "Gallop_Jump", N_JUMP)):
        d = m.duration(anim)
        out += [(str(base + k), anim, d * k / n) for k in range(n)]
    return out


def nose_ball(name, c, r, mat):
    """A small glowing ball (icosahedron) at c, in AC native axes: the December 24 red nose."""
    t = (1 + 5 ** 0.5) / 2
    V = np.array([(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
                  (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)], float)
    V = V / np.linalg.norm(V[0]) * r + c
    F = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6),
         (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10),
         (8, 6, 7), (9, 8, 1)]
    return "\n".join(['OBJECT poly', 'name "%s"' % name, "numvert 12"] + ["%.4f %.4f %.4f" % tuple(v) for v in V]
                     + ["numsurf 20"] + ["SURF 0x10\nmat %d\nrefs 3\n%d 0 0\n%d 0 0\n%d 0 0" % ((mat,) + f) for f in F]
                     + ["kids 0"])


def bake(path, prefix, scale, roles, colours, mat_base, nose_r=0.0):
    """AC materials and objects for one animal. roles: glTF material name -> object suffix (default the name);
    colours: glTF material name -> sRGB override."""
    m = Model(path)
    mats = m.g["materials"]
    matl = []
    for mt in mats:
        c = colours.get(mt["name"]) or [srgb(v) for v in mt["pbrMetallicRoughness"].get("baseColorFactor", [.5, .5, .5, 1])[:3]]
        matl.append('MATERIAL "%s_%s" rgb %.3f %.3f %.3f amb %.3f %.3f %.3f emis 0 0 0 spec 0.04 0.04 0.04 shi 8 trans 0'
                    % ((prefix, roles.get(mt["name"], mt["name"].lower().replace(".", ""))) + tuple(c) + tuple(c)))
    eat_scale = m.duration("Eating") / 6.0
    nose_at = None
    if nose_r:
        # the nose tip: the most forward vertex (glTF +z) of the idle pose, followed through every frame
        tri0 = m.triangles("Idle", 0.0)
        best = max(((k, int(np.argmax(V[:, 2])), V[:, 2].max()) for k, (mi, V, I) in enumerate(tri0)), key=lambda x: x[2])
        nose_at = best[:2]
        matl.append('MATERIAL "%s_rednose" rgb 1.000 0.080 0.040 amb 1.000 0.080 0.040 emis 1.000 0.080 0.040 '
                    'spec 0.4 0.4 0.4 shi 64 trans 0' % prefix)
    objs = []
    for fname, anim, t in frame_list(m, eat_scale):
        groups = {}
        tris = m.triangles(anim, t)
        for mi, V, I in tris:
            groups.setdefault(mi, []).append((V, I))
        kids = []
        if nose_at:
            v = tris[nose_at[0]][1][nose_at[1]]
            c = np.array([-v[2], v[1], v[0]]) * scale
            c[0] -= nose_r * 0.4                                   # a little ahead of the muzzle
            kids.append(nose_ball("%s_%s_nose" % (prefix, fname), c, nose_r, mat_base + len(mats)))
        for mi, lst in sorted(groups.items()):
            verts, surf, base = [], [], 0
            for V, I in lst:
                verts.append(np.c_[-V[:, 2], V[:, 1], V[:, 0]] * scale)   # glTF (+z nose, +y up) -> AC native
                surf += [tri + base for tri in I]
                base += len(V)
            key = np.round(np.vstack(verts), 3)
            uniq, inv = np.unique(key, axis=0, return_inverse=True)
            inv = inv.reshape(-1)
            S = []
            for tri in surf:
                a, b, c = (int(x) for x in inv[tri])
                if a != b and b != c and a != c:
                    S.append("SURF 0x10\nmat %d\nrefs 3\n%d 0 0\n%d 0 0\n%d 0 0" % (mat_base + mi, a, b, c))
            role = roles.get(mats[mi]["name"], mats[mi]["name"].lower().replace(".", ""))
            kids.append("\n".join(['OBJECT poly', 'name "%s_%s_%s"' % (prefix, fname, role), "numvert %d" % len(uniq)]
                                  + [("%.3f %.3f %.3f" % tuple(v)).replace("-0.000", "0.000") for v in uniq]
                                  + ["numsurf %d" % len(S)] + S + ["kids 0"]))
        objs.append('OBJECT group\nname "%s_%s"\nkids %d\n%s' % (prefix, fname, len(kids), "\n".join(kids)))
    return matl, objs


def ac_text(parts):
    matl, objs = [], []
    for mt, ob in parts:
        matl += mt
        objs += ob
    return "AC3Db\n" + "\n".join(matl) + "\nOBJECT world\nkids %d\n" % len(objs) + "\n".join(objs) + "\n"


# Withers (shoulder) heights in model units, measured from the side view of each idle pose, and the real ones.
DEER_SCALE = 0.95 / 2.89    # white-tailed doe about 0.95 m at the shoulder
BUCK_SCALE = 1.00 / 3.19    # buck about 1.0 m
COYOTE_SCALE = 0.60 / 2.10  # coyote about 0.6 m
NOSE_R = 0.035              # the December 24 red nose: a 7 cm glowing ball on the muzzle (an Easter egg, not biology)
# Coyote coat: grizzled buff-grey back and sides, pale throat and belly (the wolf model's grey is a timber wolf's).
COYOTE_COLOURS = {"Main": [0.55, 0.47, 0.38], "Main_Light": [0.80, 0.73, 0.62]}


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("--src", required=True, type=Path)
    a = p.parse_args()
    doe = bake(a.src / "Deer.gltf", "doe", DEER_SCALE, {"Main": "coat"}, {}, 0, NOSE_R)
    buck = bake(a.src / "Stag.gltf", "buck", BUCK_SCALE, {"Material": "coat", "Material.003": "coat2"}, {}, len(doe[0]), NOSE_R)
    (OUT / "white-tailed-deer.ac").write_text(ac_text([doe, buck]))
    coy = bake(a.src / "Wolf.gltf", "coy", COYOTE_SCALE, {}, COYOTE_COLOURS, 0)
    (OUT / "coyote.ac").write_text(ac_text([coy]))
    for f in ("white-tailed-deer.ac", "coyote.ac"):
        print("wrote %s (%d KB)" % (OUT / f, (OUT / f).stat().st_size // 1024))
    return 0


if __name__ == "__main__":
    sys.exit(main())
