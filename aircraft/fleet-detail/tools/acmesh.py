"""AC3D reader for the fleet detail baker (fgfs-mga, GPL-2.0-or-later).

Reads every OBJECT with its kids, applies each object's `rot` and `loc` down the hierarchy, and returns
flat triangles with world positions and texture coordinates. Coordinates stay in AC space: FlightGear
reads AC files with +x aft, +y up, +z to the right of the pilot (model y = -AC z)."""
import numpy as np


class Obj:
    __slots__ = ("name", "texture", "verts", "tris", "uvs", "kids", "loc", "rot", "crease")

    def __init__(self):
        self.name, self.texture = "", None
        self.verts, self.tris, self.uvs, self.kids = [], [], [], []
        self.loc, self.rot, self.crease = np.zeros(3), np.eye(3), 30.0


def _read(lines, i):
    o = Obj()
    nkids = 0
    while i < len(lines):
        p = lines[i].split()
        i += 1
        if not p:
            continue
        k = p[0]
        if k == "name":
            o.name = " ".join(p[1:]).strip('"')
        elif k == "texture":
            o.texture = " ".join(p[1:]).strip('"')
        elif k == "loc":
            o.loc = np.array([float(v) for v in p[1:4]])
        elif k == "rot":
            o.rot = np.array([float(v) for v in p[1:10]]).reshape(3, 3)
        elif k == "crease":
            o.crease = float(p[1])
        elif k == "numvert":
            n = int(p[1])
            o.verts = np.array([[float(v) for v in lines[i + j].split()[:3]] for j in range(n)]) if n else np.zeros((0, 3))
            i += n
        elif k == "numsurf":
            for _ in range(int(p[1])):
                refs = []
                while True:
                    q = lines[i].split(); i += 1
                    if q and q[0] == "refs":
                        n = int(q[1])
                        for j in range(n):
                            r = lines[i + j].split()
                            refs.append((int(r[0]), float(r[1]), float(r[2])))
                        i += n
                        break
                for j in range(1, len(refs) - 1):
                    t = (refs[0], refs[j], refs[j + 1])
                    o.tris.append([v for v, _, _ in t])
                    o.uvs.append([(u, w) for _, u, w in t])
        elif k == "kids":
            nkids = int(p[1])
            break
    for _ in range(nkids):
        while not lines[i].startswith("OBJECT"):
            i += 1
        kid, i = _read(lines, i + 1)
        o.kids.append(kid)
    return o, i


def load(path):
    lines = open(path, encoding="latin-1").read().split("\n")
    i = 0
    while not lines[i].startswith("OBJECT"):
        i += 1
    root, _ = _read(lines, i + 1)
    return root


def walk(o, M=None, t=None, out=None):
    """Yield (obj, world_vertices) for every object; AC: child verts are rotated by rot then moved by loc."""
    if M is None:
        M, t, out = np.eye(3), np.zeros(3), []
    M2 = M @ o.rot.T if o.rot is not None else M
    t2 = t + M @ o.loc
    V = (np.asarray(o.verts) @ M2.T + t2) if len(o.verts) else np.zeros((0, 3))
    out.append((o, V))
    for k in o.kids:
        walk(k, M2, t2, out)
    return out


def triangles(path, names=None, texture=None):
    """World triangles (N,3,3), uvs (N,3,2), object index per triangle and the object name list."""
    P, U, I, objnames = [], [], [], []
    for o, V in walk(load(path)):
        if not o.tris:
            continue
        if names is not None and o.name not in names:
            continue
        if texture is not None and (o.texture or "").split("/")[-1] != texture:
            continue
        objnames.append(o.name)
        tri = np.asarray(o.tris)
        P.append(V[tri]); U.append(np.asarray(o.uvs)); I.append(np.full(len(tri), len(objnames) - 1))
    if not P:
        return np.zeros((0, 3, 3)), np.zeros((0, 3, 2)), np.zeros(0, int), objnames
    return np.concatenate(P), np.concatenate(U), np.concatenate(I), objnames


if __name__ == "__main__":
    import sys
    for o, V in walk(load(sys.argv[1])):
        if len(V) and o.tris:
            lo, hi = V.min(0), V.max(0)
            print(f"{o.name:28s} {str(o.texture):28s} tris={len(o.tris):5d} x[{lo[0]:6.2f},{hi[0]:6.2f}] y[{lo[1]:6.2f},{hi[1]:6.2f}] z[{lo[2]:6.2f},{hi[2]:6.2f}]")
