#!/usr/bin/env python3
"""Bake wear maps for an aircraft texture atlas (fgfs-mga fleet detail, GPL-2.0-or-later).

    python3 bake_wear.py SPEC.json AIRCRAFT_DIR OUT_DIR [--size 2048] [--preview]

SPEC.json says which AC file and texture atlas to bake, and where the aircraft's real wear comes from
(exhaust outlets, oil breather, step and wing walk, fuel caps, door, wheels) in AC coordinates
(+x aft, +y up, +z left; FlightGear's model y = -AC z).

For every texel of the atlas the baker finds the point on the aircraft it paints (a position and
normal map rasterised from the AC triangles), then builds the wear in 3D, so soot runs aft from the
real exhaust and chips sit on real leading edges whatever the UV layout. Out:

  OUT/<atlas>-wear.png     RGB dirt masks for ALS model-combined's dirt layer (texture[4] ReflMapTex):
                           R = exhaust soot and oil, G = grime, dust, scuffs and stains,
                           B = chipped paint and scratches through to primer and aluminium
  OUT/<atlas>-normal.png   RGBA tangent-space normal map: the aircraft's own normal map (if any) with
                           scratch grooves, paint chips and dings added; alpha = specular mask
                           (dirty, sooty and scratched paint shines less)
  OUT/<atlas>-preview.png  (--preview) the atlas with the wear mixed in, to look at

The installer turns the PNGs into DXT DDS files with full mip chains on the machine that flies them.
Only numpy and Pillow are needed.
"""
import argparse
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import acmesh  # noqa: E402


# ----------------------------------------------------------------------------- rasterising
def rasterise(tris, uvs, R):
    """Position, normal, triangle-id maps (R x R) in PNG row order (row 0 = v 1)."""
    pos = np.zeros((R, R, 3), np.float32)
    nrm = np.zeros((R, R, 3), np.float32)
    tid = np.full((R, R), -1, np.int32)
    shared = np.zeros((R, R), bool)      # two faces that point different ways share these texels
    px = uvs[:, :, 0] * R - 0.5
    py = (1.0 - uvs[:, :, 1]) * R - 0.5
    fn = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    ln = np.linalg.norm(fn, axis=1)
    fn = fn / np.maximum(ln, 1e-12)[:, None]
    # larger triangles first, small detail parts last (they win overlaps they share)
    order = np.argsort(-ln)
    for t in order:
        x, y = px[t], py[t]
        x0, x1 = int(max(math.floor(x.min()), 0)), int(min(math.ceil(x.max()), R - 1))
        y0, y1 = int(max(math.floor(y.min()), 0)), int(min(math.ceil(y.max()), R - 1))
        if x1 < x0 or y1 < y0:
            continue
        den = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
        if abs(den) < 1e-12:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        a = ((y[1] - y[2]) * (gx - x[2]) + (x[2] - x[1]) * (gy - y[2])) / den
        b = ((y[2] - y[0]) * (gx - x[2]) + (x[0] - x[2]) * (gy - y[2])) / den
        c = 1.0 - a - b
        e = -0.02
        m = (a >= e) & (b >= e) & (c >= e)
        if not m.any():
            continue
        P = tris[t]
        p = a[..., None] * P[0] + b[..., None] * P[1] + c[..., None] * P[2]
        had = tid[y0:y1 + 1, x0:x1 + 1] >= 0
        clash = m & had & ((nrm[y0:y1 + 1, x0:x1 + 1] @ fn[t]) < 0.3)
        shared[y0:y1 + 1, x0:x1 + 1] |= clash
        sub_pos = pos[y0:y1 + 1, x0:x1 + 1]
        sub_pos[m] = p[m]
        nrm[y0:y1 + 1, x0:x1 + 1][m] = fn[t]
        tid[y0:y1 + 1, x0:x1 + 1][m] = t
    rasterise.shared = shared
    return pos, nrm, tid


# ----------------------------------------------------------------------------- noise
class Noise3:
    """Value noise on a hashed lattice, trilinear with smoothstep; positions in metres."""

    def __init__(self, seed):
        rng = np.random.default_rng(seed)
        self.tab = rng.random(1 << 16).astype(np.float32)
        self.perm = rng.permutation(1 << 16).astype(np.int64)

    def _h(self, i, j, k):
        h = (i * 73856093) ^ (j * 19349663) ^ (k * 83492791)
        return self.tab[self.perm[h & 0xFFFF]]

    def __call__(self, p, freq):
        q = p * np.asarray(freq, np.float32)
        i = np.floor(q).astype(np.int64)
        f = q - i
        f = f * f * (3 - 2 * f)
        out = 0
        for dx in (0, 1):
            wx = f[..., 0] if dx else 1 - f[..., 0]
            for dy in (0, 1):
                wy = f[..., 1] if dy else 1 - f[..., 1]
                for dz in (0, 1):
                    wz = f[..., 2] if dz else 1 - f[..., 2]
                    out = out + wx * wy * wz * self._h(i[..., 0] + dx, i[..., 1] + dy, i[..., 2] + dz)
        return out

    def fbm(self, p, freq, octaves=4, gain=0.5):
        freq = np.asarray(freq, np.float32)
        s, a, tot = 0, 1.0, 0
        for o in range(octaves):
            s = s + a * self(p + o * 17.31, freq * (2 ** o))
            tot += a
            a *= gain
        return s / tot


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def box_blur(a, r):
    """Separable box blur on a 2D float array, radius r texels (edges clamped)."""
    if r < 1:
        return a
    for axis in (0, 1):
        pad = [(0, 0), (0, 0)]
        pad[axis] = (r + 1, r)
        c = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis)
        if axis == 0:
            a = (c[2 * r + 1:] - c[:-2 * r - 1]) / (2 * r + 1)
        else:
            a = (c[:, 2 * r + 1:] - c[:, :-2 * r - 1]) / (2 * r + 1)
    return a


def dilate(img, cover, passes):
    """Grow covered texels outwards (mip gutters) by up to `passes` texels."""
    img = img.copy()
    cov = cover.copy()
    for _ in range(passes):
        acc = np.zeros_like(img, dtype=np.float32)
        cnt = np.zeros(cov.shape, np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sc = np.roll(cov, (dy, dx), (0, 1))
            si = np.roll(img, (dy, dx), (0, 1))
            w = sc.astype(np.float32)
            acc += si * (w[..., None] if img.ndim == 3 else w)
            cnt += w
        new = (~cov) & (cnt > 0)
        if not new.any():
            break
        v = acc / np.maximum(cnt, 1)[..., None] if img.ndim == 3 else acc / np.maximum(cnt, 1)
        img[new] = v[new]
        cov = cov | new
    return img


# ----------------------------------------------------------------------------- wear
def region_box(p, box, feather):
    """Soft 0..1 inside an axis-aligned box [[x0,x1],[y0,y1],[z0,z1]] in metres."""
    w = 1.0
    for ax in range(3):
        lo, hi = box[ax]
        w = w * smooth(lo - feather, lo, p[..., ax]) * (1 - smooth(hi, hi + feather, p[..., ax]))
    return w


def plume(p, n, src, spread0, spread, length, side_ok=0.35):
    """Streak running aft (+x) from src that clings to the skin: wide lateral, short vertical reach."""
    d = p - np.asarray(src, np.float32)
    a = d[..., 0]
    w = spread0 + spread * np.maximum(a, 0)
    lat = np.abs(d[..., 2]) / w
    ver = np.maximum(d[..., 1] - 0.05, 0) / (0.08 + 0.10 * np.maximum(a, 0))   # rising above the outlet fades
    ahead = smooth(-0.06, 0.02, a)
    body = np.exp(-lat * lat) * np.exp(-ver * ver) * np.exp(-np.maximum(a, 0) / length) * ahead
    facing = smooth(side_ok, -0.4, n[..., 1])                       # undersides and sides, not tops
    return body * facing


def bake(spec, acdir, R, seed=7):
    tris, uvs, oid, names = acmesh.triangles(os.path.join(acdir, spec["ac"]), texture=spec["atlas"])
    skip = set(spec.get("skip_objects", []))
    if skip:
        keep = np.array([names[i] not in skip for i in oid])
        tris, uvs, oid = tris[keep], uvs[keep], oid[keep]
    print(f"  {len(tris)} triangles from {len(set(oid.tolist()))} objects", flush=True)
    pos, nrm, tid = rasterise(tris, uvs, R)
    cover = tid >= 0
    obj = np.full((R, R), -1, np.int32)
    obj[cover] = oid[tid[cover]]
    name_of = np.array(names + ["-"])
    objname = name_of[obj]

    N = Noise3(seed)
    p, n = pos, nrm
    soot = np.zeros((R, R), np.float32)
    grime = np.zeros((R, R), np.float32)
    chips = np.zeros((R, R), np.float32)
    height = np.zeros((R, R), np.float32)
    scratch_zone = np.full((R, R), 0.08, np.float32)                # light hairlines everywhere

    def in_objs(lst):
        return np.isin(objname, lst) if lst else np.zeros((R, R), bool)

    streak = N.fbm(p, (1.2, 9.0, 26.0), 4)                           # long along x, fine across
    vstreak = N.fbm(p, (30.0, 1.4, 30.0), 3)                         # rain runs down sides

    # exhaust soot: dark, sharp at the stack, smoky and streaky aft
    for ex in spec.get("exhaust", []):
        pl = plume(p, n, ex["at"], ex.get("spread0", 0.05), ex.get("spread", 0.16), ex.get("length", 1.6))
        soot += ex.get("strength", 1.0) * pl * (0.45 + 0.75 * smooth(0.35, 0.75, streak))
    # oil from the breather and cowl seams: thin, darker runs along the belly
    for oil in spec.get("oil", []):
        pl = plume(p, n, oil["at"], 0.02, 0.05, oil.get("length", 2.5), side_ok=0.0)
        runs = smooth(0.55, 0.8, N.fbm(p, (0.8, 6.0, 55.0), 3))
        soot += oil.get("strength", 0.8) * pl * (0.25 + 0.9 * runs)

    # grime: underside film, wheel spray, rain runs on the sides, panel-line dirt from the stock normal map
    under = smooth(0.15, -0.75, n[..., 1])
    film = N.fbm(p, (3.0, 3.0, 3.0), 4)
    grime += spec.get("underside", 0.28) * under * (0.4 + 0.8 * film)
    sides = 1 - smooth(0.25, 0.7, np.abs(n[..., 1]))
    grime += spec.get("rain_runs", 0.16) * sides * smooth(0.55, 0.85, vstreak)
    for w in spec.get("wheels", []):                                 # spray aft of each tyre
        d = p - np.asarray(w["at"], np.float32)
        a = np.maximum(d[..., 0], 0)
        r = np.sqrt(d[..., 1] ** 2 + d[..., 2] ** 2) / (0.25 + 0.35 * a)
        grime += w.get("strength", 0.5) * np.exp(-r * r) * np.exp(-a / w.get("length", 2.0)) \
            * smooth(-0.1, 0.0, d[..., 0]) * (0.5 + 0.7 * film)
    for g in spec.get("grimy_objects", []):                          # gear legs, wheel fairings, tyres
        grime += g.get("strength", 0.5) * in_objs(g["objects"]) * (0.5 + 0.6 * film) \
            * smooth(g.get("above", 9.0), g.get("below", -9.0), p[..., 1])

    # contact areas: wing walk, step, door, fuel caps, cowl latches, oil door
    for z in spec.get("scuffs", []):
        w = region_box(p, z["box"], z.get("feather", 0.08))
        if z.get("top_only"):
            w = w * smooth(0.3, 0.7, n[..., 1])
        boots = smooth(0.45, 0.8, N.fbm(p, (9.0, 9.0, 9.0), 4))
        grime += z.get("grime", 0.5) * w * (0.35 + 0.9 * boots)
        chips += z.get("chips", 0.0) * w * smooth(0.62, 0.8, N.fbm(p + 5, (40.0, 40.0, 40.0), 3))
        scratch_zone = np.maximum(scratch_zone, z.get("scratches", 0.6) * w)
    for f in spec.get("fuel_caps", []):                              # 100LL stains: ring plus drips aft
        d = p - np.asarray(f["at"], np.float32)
        r = np.sqrt(d[..., 0] ** 2 + d[..., 2] ** 2)
        ring = np.exp(-((r - 0.045) / 0.02) ** 2) + 0.6 * np.exp(-(r / 0.05) ** 2)
        drip = np.exp(-(d[..., 2] / 0.035) ** 2) * smooth(0.0, 0.03, d[..., 0]) * np.exp(-d[..., 0] / 0.22)
        near_top = smooth(0.2, 0.6, n[..., 1]) * (np.abs(d[..., 1]) < 0.15)
        grime += 0.45 * near_top * (ring + 0.8 * drip * smooth(0.4, 0.7, streak))
        scratch_zone = np.maximum(scratch_zone, 0.9 * near_top * np.exp(-(r / 0.09) ** 2))

    # leading edges: erosion chips, bug strikes, small dings
    fwd = smooth(-0.35, -0.85, n[..., 0])
    le = in_objs(spec.get("leading_edge_objects", [])) * fwd
    le = le + spec.get("nose_chips", 0.0) * fwd * region_box(p, spec.get("nose_box", [[9, 9]] * 3), 0.1)
    cell = N.fbm(p, (55.0, 55.0, 55.0), 3)
    chip = smooth(0.60, 0.66, cell) * smooth(0.25, 0.75, N.fbm(p + 3, (6.0, 6.0, 6.0), 2))
    chips += spec.get("le_chips", 0.9) * le * chip
    bugs = smooth(0.80, 0.84, N(p + 11, (260.0, 260.0, 260.0)))
    grime += 0.6 * le * bugs
    for pr in spec.get("prop", []):                                  # prop blade leading edges take the most
        m = in_objs(pr["objects"]).astype(np.float32)
        chips += pr.get("strength", 1.0) * m * smooth(0.45, 0.65, N.fbm(p, (80.0, 80.0, 80.0), 3)) * \
            smooth(pr.get("min_radius", 0.3), pr.get("max_radius", 0.9),
                   np.abs(p[..., pr.get("axis", 2)] - pr.get("center", 0.0)))
    dings = smooth(0.86, 0.9, N(p + 23, (14.0, 14.0, 14.0)))
    height -= 0.6 * dings * (le > 0.2)

    # hairline scratches: anti-aliased strokes drawn at 2x, density set by scratch_zone
    rng = np.random.default_rng(seed + 1)
    S = 2 * R
    sc_img = Image.new("L", (S, S), 0)
    dr = ImageDraw.Draw(sc_img)
    cy, cx = np.nonzero(cover)
    if len(cy):
        ncand = int(spec.get("scratch_count", 9000) * (R / 2048) ** 2)
        pick = rng.integers(0, len(cy), ncand * 4)
        zone = scratch_zone[cy[pick], cx[pick]]
        keep = rng.random(len(pick)) < zone
        pick = pick[keep][:ncand]
        for k in pick:
            x, y = cx[k] * 2.0 + 1, cy[k] * 2.0 + 1
            ang = rng.uniform(0, math.pi)
            ln = rng.uniform(3, 26) * (R / 2048)            # 1.5 to 13 mm on a 2048 PA28 atlas
            curve = rng.normal(0, 0.15)
            pts = []
            for s in np.linspace(-0.5, 0.5, 6):
                a = ang + curve * s
                pts.append((x + math.cos(a) * ln * 2 * s, y + math.sin(a) * ln * 2 * s))
            dr.line(pts, fill=int(rng.uniform(60, 200)), width=1)
    scr = np.asarray(sc_img.resize((R, R), Image.BOX), np.float32) / 255.0
    scr *= cover
    chips += 0.22 * scr          # hairlines mostly catch the light (normal map); only deep ones show primer
    height -= 0.8 * scr

    # chips are holes in the paint: depth with a crisp rim
    chip_h = smooth(0.15, 0.4, chips)
    height -= 1.6 * chip_h

    soot = np.clip(soot, 0, 1) * cover
    grime = np.clip(grime, 0, 1) * cover
    chips = np.clip(chips, 0, 1) * cover
    quiet = np.zeros((R, R), np.float32)
    if spec.get("uv_guard"):
        # Some stock models map the belly as a thin sliver of a side view, or let the top and bottom of a wing
        # share one patch of texture. Wear baked at a 3D place smears along the sliver or shows on both sides,
        # so it is left out there (the paint stays clean rather than wrong).
        e1 = tris[:, 1] - tris[:, 0]; e2 = tris[:, 2] - tris[:, 0]
        a3 = 0.5 * np.linalg.norm(np.cross(e1, e2), axis=1)
        u1 = (uvs[:, 1] - uvs[:, 0]) * R; u2 = (uvs[:, 2] - uvs[:, 0]) * R
        a2 = 0.5 * np.abs(u1[:, 0] * u2[:, 1] - u1[:, 1] * u2[:, 0])
        dens = a2 / np.maximum(a3, 1e-9)
        ok = a3 > 1e-6
        ref = np.median(np.repeat(dens[ok], np.clip((a2[ok] / max(a2[ok].mean(), 1e-9)).astype(int) + 1, 1, 50)))
        squeezed = np.zeros((R, R), bool)
        squeezed[cover] = dens[tid[cover]] < spec.get("uv_guard_ratio", 0.2) * ref
        q = (squeezed | rasterise.shared).astype(np.float32)
        q = np.clip(box_blur(q, max(2, R // 512)) * 2.0, 0, 1) * cover
        quiet = q
        keep = 1.0 - q
        # even dust is true of both sides, so some grime stays; soot, scuffs and chips are tied to one place
        soot, grime, chips, height = soot * keep, grime * (keep + 0.4 * q), chips * keep, height * keep
        print(f"  uv guard: {squeezed[cover].mean() * 100:.1f}% stretched, {rasterise.shared[cover].mean() * 100:.1f}% shared"
              " texels kept clean", flush=True)
    return dict(tris=tris, pos=pos, nrm=nrm, cover=cover, soot=soot, grime=grime, chips=chips, height=height * cover,
                quiet=quiet)


# ----------------------------------------------------------------------------- ambient occlusion
def bake_ao(tris, pos, nrm, cover, out_res, rays=32, reach=1.2, voxel=0.03, seed=3):
    """Ambient occlusion from the aircraft itself: rays over the hemisphere of each texel, marched through a
    voxel grid of the model. Returns occlusion 0..1 at out_res (sampled from the full-size maps)."""
    R = pos.shape[0]
    step = max(1, R // out_res)
    P = pos[::step, ::step].reshape(-1, 3); Nn = nrm[::step, ::step].reshape(-1, 3)
    C = cover[::step, ::step].reshape(-1)
    lo = tris.reshape(-1, 3).min(0) - 0.2; hi = tris.reshape(-1, 3).max(0) + 0.2
    dims = np.ceil((hi - lo) / voxel).astype(int) + 1
    occ = np.zeros(dims, bool)
    rng = np.random.default_rng(seed)
    for t in tris:                                   # fill voxels by sampling each triangle
        e1, e2 = t[1] - t[0], t[2] - t[0]
        n = int(np.ceil(max(np.linalg.norm(e1), np.linalg.norm(e2)) / (voxel * 0.5))) + 1
        u, v = np.meshgrid(np.linspace(0, 1, n), np.linspace(0, 1, n))
        m = u + v <= 1
        q = t[0] + u[m, None] * e1 + v[m, None] * e2
        ix = ((q - lo) / voxel).astype(int)
        occ[ix[:, 0], ix[:, 1], ix[:, 2]] = True
    idx = np.nonzero(C)[0]
    p0, n0 = P[idx], Nn[idx]
    # tangent frame per texel
    a = np.where(np.abs(n0[:, 0:1]) < 0.9, np.array([[1.0, 0, 0]]), np.array([[0, 1.0, 0]]))
    t1 = np.cross(n0, a); t1 /= np.maximum(np.linalg.norm(t1, axis=1, keepdims=True), 1e-9)
    t2 = np.cross(n0, t1)
    hit = np.zeros(len(idx), np.float32)
    steps = np.arange(2.0, reach / voxel, 1.0) * voxel
    for k in range(rays):                            # cosine-weighted directions (stratified)
        r1 = (k + rng.random()) / rays; r2 = rng.random()
        rr, ph = np.sqrt(r1), 2 * math.pi * r2
        d = t1 * (rr * math.cos(ph)) + t2 * (rr * math.sin(ph)) + n0 * math.sqrt(1 - r1)
        blocked = np.zeros(len(idx), bool)
        start = p0 + n0 * (1.6 * voxel)
        for sdist in steps:
            q = ((start + d * sdist - lo) / voxel).astype(int)
            ok = np.all((q >= 0) & (q < dims), axis=1) & ~blocked
            b = np.zeros(len(idx), bool)
            b[ok] = occ[q[ok, 0], q[ok, 1], q[ok, 2]]
            blocked |= b
        hit += blocked
    ao = np.zeros(len(C), np.float32); ao[idx] = hit / rays
    side = int(round(math.sqrt(len(C))))
    return ao.reshape(side, side), C.reshape(side, side)


# ----------------------------------------------------------------------------- light glow (light map)
def bake_lights(pos, nrm, cover, lights, R):
    """Four-channel light map: each channel is the glow of one group of lights on the skin around them."""
    out = np.zeros((R, R, 4), np.float32)
    for L in lights:
        c = L["channel"]
        for at in L["at"]:
            d = pos - np.asarray(at, np.float32)
            dist = np.sqrt((d * d).sum(-1))
            facing = np.clip(-(d * nrm).sum(-1) / np.maximum(dist, 1e-6), 0, 1) * 0.6 + 0.4
            glow = np.exp(-(dist / L.get("radius", 0.35)) ** 2) * facing
            out[..., c] = np.maximum(out[..., c], glow * L.get("strength", 1.0))
    return np.clip(out, 0, 1) * cover[..., None]


def normal_from_height(h, strength):
    """Tangent-space normal (+x along +u, +y along +v, PNG rows run down so v = -row)."""
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    gy = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * 0.5
    nx, ny, nz = -gx * strength, -gy * strength, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / ln, ny / ln, nz / ln], -1)


def combine_normals(base, detail):
    """Whiteout blend of two tangent-space normals (both decoded, -1..1)."""
    x = base[..., 0] + detail[..., 0]
    y = base[..., 1] + detail[..., 1]
    z = base[..., 2] * detail[..., 2]
    ln = np.sqrt(x * x + y * y + z * z)
    return np.stack([x / ln, y / ln, z / ln], -1)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("spec")
    ap.add_argument("aircraft_dir")
    ap.add_argument("out_dir")
    ap.add_argument("--size", type=int, default=2048)
    ap.add_argument("--preview", action="store_true")
    a = ap.parse_args()
    specs = json.load(open(a.spec))
    os.makedirs(a.out_dir, exist_ok=True)
    for spec in specs["atlases"]:
        R = spec.get("size", a.size)
        stem = spec.get("out", os.path.splitext(spec["atlas"])[0])
        print(f"bake {spec['atlas']} at {R}", flush=True)
        b = bake(spec, a.aircraft_dir, R)
        cov = b["cover"]
        gutter = max(8, R // 128)
        wear = np.stack([b["soot"], b["grime"], b["chips"]], -1)
        wear = dilate(wear, cov, gutter)
        wear8 = (np.clip(wear, 0, 1) * 255 + 0.5).astype(np.uint8)
        # alpha = reflection (gloss) map, read by ALS when reflect-map-enabled is 1: clear-coat paint reflects a
        # little, bare aluminium in chips more, soot, oil and grime hardly at all
        dirt = np.clip(wear[..., 0] + 0.8 * wear[..., 1], 0, 1)
        if spec.get("wear_alpha_from"):      # the aircraft's own reflection map, dulled where it is dirty
            al = Image.open(os.path.join(a.aircraft_dir, spec["wear_alpha_from"])).convert("RGBA").split()[3]
            base = np.asarray(al.resize((R, R), Image.LANCZOS), np.float32) / 255.0
        else:
            base = np.full((R, R), spec.get("paint_gloss", 0.32), np.float32)
        gloss = base * (1 - 0.85 * dirt) + 0.35 * wear[..., 2] * (1 - dirt)
        al8 = (np.clip(gloss, 0, 1) * 255 + 0.5).astype(np.uint8)
        Image.fromarray(np.dstack([wear8, al8]), "RGBA").save(os.path.join(a.out_dir, stem + "-wear.png"), optimize=True)

        # ambient occlusion (grain slot: rgb black, alpha = how much the albedo darkens)
        if spec.get("ao", True):
            ar = spec.get("ao_size", 1024)
            ao, aoc = bake_ao(b["tris"], b["pos"], b["nrm"], cov, min(512, ar))
            ao = smooth(0.08, 0.85, ao) * spec.get("ao_strength", 0.75)
            stq = R // ao.shape[0]
            ao = ao * (1.0 - b["quiet"][::stq, ::stq][:ao.shape[0], :ao.shape[1]])
            ao = dilate(ao, aoc, 8)
            ao = np.asarray(Image.fromarray((ao * 255).astype(np.uint8)).resize((ar, ar), Image.BICUBIC), np.uint8)
            z = np.zeros_like(ao)
            Image.fromarray(np.dstack([z, z, z, ao]), "RGBA").save(os.path.join(a.out_dir, stem + "-ao.png"), optimize=True)
        # light glow on the skin (light map, four channels)
        if spec.get("lights"):
            lr = spec.get("light_size", 1024); stp = R // lr
            lm = bake_lights(b["pos"][::stp, ::stp], b["nrm"][::stp, ::stp], cov[::stp, ::stp], spec["lights"], lr)
            if spec.get("light_keep_from"):   # the aircraft's own light map stays in its channel
                own = Image.open(os.path.join(a.aircraft_dir, spec["light_keep_from"])).convert("RGB")
                own = np.asarray(own.resize((lr, lr), Image.LANCZOS), np.float32) / 255.0
                ch = spec.get("light_keep_channel", 0)
                lm[..., ch] = np.maximum(lm[..., ch], own[..., ch])
            lm = lm * (1.0 - b["quiet"][::stp, ::stp])[..., None]
            lm = dilate(lm, cov[::stp, ::stp], 6)
            Image.fromarray((lm * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(a.out_dir, stem + "-light.png"), optimize=True)

        if spec.get("normal_map", True) is False:
            print(f"  no normal map for this atlas (spec normal_map false)", flush=True)
            continue
        det = normal_from_height(b["height"], spec.get("bump", 1.2))
        if spec.get("base_normal"):
            bn = Image.open(os.path.join(a.aircraft_dir, spec["base_normal"])).convert("RGB")
            bn = np.asarray(bn.resize((R, R), Image.LANCZOS), np.float32) / 127.5 - 1.0
            nm = combine_normals(bn, det)
        else:
            nm = det
        spec_mask = 1.0 - 0.65 * b["soot"] - 0.45 * b["grime"] - 0.25 * b["chips"]
        spec_mask = np.clip(spec_mask, 0.15, 1.0)
        nm = dilate(nm, cov, gutter)
        spec_mask = dilate(spec_mask, cov, gutter)
        spec_mask[~cov & (spec_mask == 0)] = 1.0
        rgba = np.concatenate([(nm * 0.5 + 0.5), spec_mask[..., None]], -1)
        Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(
            os.path.join(a.out_dir, stem + "-normal.png"), optimize=True)

        if a.preview and spec.get("preview_base"):
            base = Image.open(os.path.join(a.aircraft_dir, spec["preview_base"])).convert("RGB")
            col = np.asarray(base.resize((R, R), Image.LANCZOS), np.float32) / 255.0
            col = preview_mix(col, wear, spec)
            Image.fromarray((col * 255).astype(np.uint8)).save(os.path.join(a.out_dir, stem + "-preview.png"))
        print(f"  coverage {cov.mean() * 100:.0f}% of the atlas; soot {b['soot'].max():.2f} "
              f"grime {b['grime'].max():.2f} chips {b['chips'].max():.2f}", flush=True)


DIRT_COLORS = ((0.075, 0.062, 0.05), (0.36, 0.32, 0.27), (0.70, 0.71, 0.70))


def preview_mix(col, wear, spec):
    """What ALS's dirt layer does (mix toward each colour by smoothstep(mask * factor))."""
    fac = spec.get("dirt_factor", (1.0, 1.0, 1.0))
    for c in range(3):
        f = smooth(0.0, 1.0, wear[..., c] * fac[c])[..., None]
        col = col * (1 - f) + np.asarray(DIRT_COLORS[c], np.float32) * f
    return col


if __name__ == "__main__":
    main()
