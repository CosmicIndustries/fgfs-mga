#!/usr/bin/env python3
"""Turn a textured GLB (a generated figure) into a small AC3D model with one PNG texture.

    python3 tools/glb_to_ac.py IN.glb OUT.ac [--faces 18000] [--height 2.74] [--tex 1024]
                               [--yaw DEG] [--views VIEWS.png]

- scales the figure to --height metres, feet on y = 0, centred over the origin;
- turns glTF axes (Y up, face toward +Z) into the AC3D/FlightGear model axes used by
  make_models.py (Y up, face toward -X), then turns --yaw more if the face isn't toward -X;
- cuts the mesh down to about --faces triangles (quadric decimation, fast_simplification), then
  takes each new corner's texture coordinate from the original surface just inside that corner's
  triangle, so the one baked texture still fits;
- writes OUT.ac and OUT's texture next to it (same name, .png, at most --tex pixels a side);
- --views writes front and side pictures of the result (texture colours) to check by eye.

Needs: trimesh, fast_simplification, scipy, numpy, pillow (matplotlib for --views).
GPL-2.0-or-later (fgfs-mga). The generated mesh and texture are the user's own Higgsfield output.
"""
import argparse
import os
import sys

import numpy as np


def load(path):
    import trimesh
    sc = trimesh.load(path, force="scene")
    meshes = []
    for name, geom in sc.geometry.items():
        if not hasattr(geom, "faces") or len(geom.faces) == 0:
            continue
        nodes = sc.graph.geometry_nodes.get(name, [])
        for node in nodes or [None]:
            g = geom.copy()
            if node is not None:
                g.apply_transform(sc.graph.get(node)[0])
            meshes.append(g)
    if not meshes:
        sys.exit("no mesh in " + path)
    # the figure's texture: the base colour image of the biggest textured part
    tex, uv_mesh = None, None
    for g in sorted(meshes, key=lambda m: -len(m.faces)):
        vis = getattr(g, "visual", None)
        mat = getattr(vis, "material", None)
        img = None
        if mat is not None:
            img = getattr(mat, "baseColorTexture", None) or getattr(mat, "image", None)
        if img is not None and getattr(vis, "uv", None) is not None:
            tex, uv_mesh = img, g
            break
    if uv_mesh is None:
        sys.exit("no textured part with texture coordinates in " + path)
    if len(meshes) > 1:
        print(f"note: {len(meshes)} parts; using the textured one ({len(uv_mesh.faces)} triangles)")
    return uv_mesh, tex


def to_model_axes(v, yaw_deg):
    # glTF (x right, y up, z front) -> model (x back, y up, z right): x' = -z, y' = y, z' = x
    out = np.column_stack([-v[:, 2], v[:, 1], v[:, 0]])
    if yaw_deg:
        a = np.radians(yaw_deg)
        c, s = np.cos(a), np.sin(a)
        x, z = out[:, 0].copy(), out[:, 2].copy()
        out[:, 0] = c * x + s * z
        out[:, 2] = -s * x + c * z
    return out


def decimate(v, f, target):
    if len(f) <= target:
        return v, f
    import fast_simplification
    ratio = 1.0 - target / len(f)
    v2, f2 = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), target_reduction=ratio)
    return np.asarray(v2, float), np.asarray(f2, int)


def corner_uvs(orig, uv, v2, f2):
    """Texture coordinates for every corner of the new triangles, from the original surface."""
    import trimesh
    tri = v2[f2]                                   # (n, 3, 3)
    cen = tri.mean(axis=1, keepdims=True)
    q = (tri + (cen - tri) * 0.08).reshape(-1, 3)  # a little inside each triangle, off the seams
    # nearest point on the original surface: the closest of the 8 triangles whose centres are
    # nearest (scipy's k-d tree; keeps rtree out of the needs)
    from scipy.spatial import cKDTree
    tris = orig.triangles
    _, cand = cKDTree(tris.mean(axis=1)).query(q, k=8)
    best_d = np.full(len(q), np.inf)
    pts = np.zeros_like(q)
    fid = np.zeros(len(q), int)
    for j in range(cand.shape[1]):
        c = cand[:, j]
        p = trimesh.triangles.closest_point(tris[c], q)
        d = ((p - q) ** 2).sum(axis=1)
        better = d < best_d
        best_d[better], pts[better], fid[better] = d[better], p[better], c[better]
    bary = trimesh.triangles.points_to_barycentric(orig.triangles[fid], pts)
    bary = np.clip(bary, 0, 1)
    bary /= bary.sum(axis=1, keepdims=True)
    cu = (uv[orig.faces[fid]] * bary[:, :, None]).sum(axis=1)
    return cu.reshape(-1, 3, 2)


def write_ac(path, texname, v, f, cuv):
    out = ["AC3Db",
           'MATERIAL "fur" rgb 1 1 1  amb 1 1 1  emis 0 0 0  spec 0.04 0.04 0.04  shi 6  trans 0',
           "OBJECT world", "kids 1",
           "OBJECT poly", 'name "bigfoot"', f'texture "{texname}"', "crease 45.0",
           f"numvert {len(v)}"]
    out += [f"{x:.4f} {y:.4f} {z:.4f}" for x, y, z in v]
    out.append(f"numsurf {len(f)}")
    for i, fc in enumerate(f):
        out += ["SURF 0x10", "mat 0", "refs 3"]
        out += [f"{fc[k]} {cuv[i, k, 0]:.5f} {cuv[i, k, 1]:.5f}" for k in range(3)]
    out.append("kids 0")
    with open(path, "w", encoding="ascii") as fh:
        fh.write("\n".join(out) + "\n")


def views(path, v, f, cuv, img):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.collections import PolyCollection
    a = np.asarray(img.convert("RGB"), float) / 255
    h, w = a.shape[:2]
    c = cuv.mean(axis=1)
    col = a[np.clip(((1 - c[:, 1]) * (h - 1)).astype(int), 0, h - 1),
            np.clip((c[:, 0] * (w - 1)).astype(int), 0, w - 1)]
    fig, axs = plt.subplots(1, 3, figsize=(12, 6))
    # front: looking from -X toward +X (screen right = -z); side: from +Z (screen right = -x)
    for ax, (ix, sx, depth, title) in zip(axs, [(2, -1, 0, "front (from -X)"), (0, -1, 2, "left side (from +Z)"),
                                               (2, 1, 0, "back (from +X)")]):
        d = v[f][:, :, depth].mean(axis=1)
        # draw far to near: from -X the far side is +x; from +Z it's -z; from +X it's -x
        order = np.argsort(-d) if title.startswith("front") else np.argsort(d)
        polys = np.stack([sx * v[f][:, :, ix], v[f][:, :, 1]], axis=-1)
        ax.add_collection(PolyCollection(polys[order], facecolors=col[order], edgecolors="none"))
        ax.set_xlim(-1.6, 1.6); ax.set_ylim(-0.05, 3.1); ax.set_aspect("equal"); ax.set_title(title)
    fig.savefig(path, dpi=80)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("glb"); ap.add_argument("out")
    ap.add_argument("--faces", type=int, default=18000)
    ap.add_argument("--height", type=float, default=2.74)
    ap.add_argument("--tex", type=int, default=1024)
    ap.add_argument("--yaw", type=float, default=0.0)
    ap.add_argument("--views")
    a = ap.parse_args()
    import trimesh
    from PIL import Image
    mesh, tex = load(a.glb)
    uv = np.asarray(mesh.visual.uv, float)
    v = to_model_axes(np.asarray(mesh.vertices, float), a.yaw)
    v[:, 1] -= v[:, 1].min()
    v *= a.height / v[:, 1].max()
    v[:, 0] -= (v[:, 0].min() + v[:, 0].max()) / 2
    v[:, 2] -= (v[:, 2].min() + v[:, 2].max()) / 2
    orig = trimesh.Trimesh(v, np.asarray(mesh.faces), process=False)
    v2, f2 = decimate(v, np.asarray(mesh.faces), a.faces)
    if len(f2) == len(mesh.faces):      # not cut down: keep the file's own texture coordinates
        cuv = uv[f2].copy()
    else:
        cuv = corner_uvs(orig, uv, v2, f2)
    # trimesh already turns glTF's top-down v into bottom-up v on load, as AC3D wants it
    img = tex if isinstance(tex, Image.Image) else Image.open(tex)
    img = img.convert("RGB")
    if max(img.size) > a.tex:
        img.thumbnail((a.tex, a.tex), Image.LANCZOS)
    base = os.path.splitext(a.out)[0]
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    texname = os.path.basename(base) + ".png"
    img.save(base + ".png", optimize=True)
    write_ac(a.out, texname, v2, f2, cuv)
    print(f"{a.out}: {len(f2)} triangles (from {len(mesh.faces)}), {len(v2)} vertices, "
          f"height {v2[:, 1].max():.2f} m, width {np.ptp(v2[:, 2]):.2f} m, depth {np.ptp(v2[:, 0]):.2f} m, "
          f"texture {img.size[0]}x{img.size[1]}")
    if a.views:
        views(a.views, v2, f2, cuv, img)


if __name__ == "__main__":
    main()
