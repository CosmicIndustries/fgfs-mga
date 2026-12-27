"""Model Studio logic (no Qt): an aircraft's exterior model as FlightGear places it, model checks, and the
ground-attitude test ("this is how we test planes").

The ground-attitude test pitches the model nose-up about the main-wheel contact in steps and reports every
part's height above the ground at each step, the first part to touch, and the angle where the tail (or
anything that isn't a wheel) first strikes; with side-view pictures of the model at each step. It is the
general form of the test first written for the Cosmic Ag models (cosmic-ag-models/ground_test.py): the pivot
is found from the model itself (the lowest points, mains behind the nose wheel on a tricycle, ahead of the
tail wheel on a taildragger) or set by hand.

Axes are FlightGear's model axes: x aft, y right, z up, metres. AC3D files are y-up; FlightGear maps AC3D
(x, y, z) to model (x, -z, y), as the original ground_test.py did.
"""
from __future__ import annotations

import math
import re
import xml.etree.ElementTree as ET
from pathlib import Path

from ..ac3d import parse_ac3d, _local_matrix, _compose, _mat_vec
from ..cockpit_3d import resolve_fg_path, _set_file_chain, _child, _text

GROUND_EPS = 0.01          # 1 cm: below this a part counts as touching
DEFAULT_ANGLES = [0, 2, 4, 6, 8, 10, 12, 14, 16]
WHEELISH = re.compile(r"(wheel|tire|tyre|gear|strut|oleo|axle|brake|fairing|pant|spat|ski|float)", re.I)
INTERIOR = re.compile(r"(interior|cockpit|panel|instrument|pilot|copilot|seat|yoke|stick|glass|canopy_in|shadow)", re.I)
# Light volumes and effects are drawn shapes, not airframe: an ALS landing-light cone reaches below the wheels
# (FGAddon PA28, cloud check Dec 27). Left out of the ground test, both as sub-models and as objects.
EFFECTS = re.compile(r"(light|als\b|beacon|strobe|cone|beam|shadow|glow|halo|flare|smoke|contrail|particle|procedural)", re.I)


def _num(node, tag, default=0.0):
    if node is None:
        return default
    v = node.find(tag)
    try:
        return float(v.text) if v is not None and v.text else default
    except ValueError:
        return default


def _offsets(node):
    o = node.find("offsets") if node is not None else None
    return (_num(o, "x-m"), _num(o, "y-m"), _num(o, "z-m"),
            _num(o, "roll-deg"), _num(o, "pitch-deg"), _num(o, "heading-deg"))


def _rot(roll, pitch, heading):
    """FlightGear model offsets: heading about z, pitch about y (nose up positive), roll about x."""
    cr, sr = math.cos(math.radians(roll)), math.sin(math.radians(roll))
    cp, sp = math.cos(math.radians(pitch)), math.sin(math.radians(pitch))
    ch, sh = math.cos(math.radians(heading)), math.sin(math.radians(heading))
    rz = ((ch, -sh, 0), (sh, ch, 0), (0, 0, 1))
    ry = ((cp, 0, sp), (0, 1, 0), (-sp, 0, cp))     # x aft: nose up moves -x points up (+z)
    rx = ((1, 0, 0), (0, cr, -sr), (0, sr, cr))
    def mul(a, b):
        return tuple(tuple(sum(a[r][k] * b[k][c] for k in range(3)) for c in range(3)) for r in range(3))
    return mul(rz, mul(ry, rx))


def _apply(m, t, p):
    v = _mat_vec(m, p)
    return (v[0] + t[0], v[1] + t[1], v[2] + t[2])


def ac_objects(path: Path):
    """{top-level object name: [(x, y, z) model axes]} plus texture names, from an AC3D file."""
    root, _ = parse_ac3d(path)
    out, textures = {}, set()
    ident = ((1, 0, 0), (0, 1, 0), (0, 0, 1))

    def walk(node, r, t, label):
        lr, lt = _local_matrix(node)
        r2, t2 = _compose(r, t, lr, lt)
        if node.texture:
            textures.add(node.texture)
        if node.vertices:
            pts = out.setdefault(label or node.name or "unnamed", [])
            for v in node.vertices:
                w = _mat_vec(r2, v)
                w = (w[0] + t2[0], w[1] + t2[1], w[2] + t2[2])
                pts.append((w[0], -w[2], w[1]))       # AC3D y-up -> FlightGear model axes
        for c in node.children:
            walk(c, r2, t2, label or (c.name if node is root else ""))

    for top in root.children:
        walk(top, ident, (0.0, 0.0, 0.0), top.name or "unnamed")
    return out, textures


def exterior_model(set_file: str, aircraft_dir: str, fg_root: str | None = None, depth: int = 2):
    """The exterior model of a -set.xml as FlightGear places it: {parts: {name: points}, files, textures,
    missing_textures, warnings, model_xml}. Interior and instrument sub-models are left out of the ground test
    (they never touch the ground) but counted."""
    chain = _set_file_chain(Path(set_file))
    model_ref, model_src = "", Path(set_file)
    for f, r in chain:
        sim = _child(r, "sim")
        sim = sim if sim is not None else r
        m = _child(sim, "model")
        if m is not None and _text(m, "path"):
            model_ref, model_src = _text(m, "path"), f
            break
    if not model_ref:
        raise ValueError("this -set.xml names no /sim/model/path")
    path = resolve_fg_path(model_ref, model_src, aircraft_dir, fg_root)
    if not path:
        raise ValueError("model %s not found" % model_ref)
    parts, files, textures, missing, warnings, skipped, skipped_fx = {}, [], set(), set(), [], 0, []
    ident = ((1, 0, 0), (0, 1, 0), (0, 0, 1))

    def add_ac(ac, m, t, prefix):
        nonlocal skipped
        try:
            objs, tex = ac_objects(ac)
        except (OSError, ValueError) as e:
            warnings.append("%s: %s" % (ac.name, e))
            return
        files.append(str(ac))
        for tx in tex:
            textures.add(tx)
            if not (ac.parent / tx).is_file():
                missing.add(tx)
        for name, pts in objs.items():
            key = (prefix + "/" + name) if prefix else name
            if EFFECTS.search(key):
                skipped_fx.append(key)
                continue
            parts.setdefault(key, []).extend(_apply(m, t, p) for p in pts)

    def load(xml_or_ac: Path, m, t, prefix, level):
        nonlocal skipped
        if xml_or_ac.suffix.lower() == ".ac":
            add_ac(xml_or_ac, m, t, prefix)
            return
        try:
            root = ET.parse(xml_or_ac).getroot()
        except (OSError, ET.ParseError) as e:
            warnings.append("%s: %s" % (xml_or_ac.name, e))
            return
        x, y, z, ro, pi, he = _offsets(root)
        m2 = _rot(ro, pi, he)
        m2 = tuple(tuple(sum(m[r][k] * m2[k][c] for k in range(3)) for c in range(3)) for r in range(3))
        t2 = _apply(m, t, (x, y, z))
        geo = (root.findtext("path") or "").strip()
        if geo:
            p = resolve_fg_path(geo, xml_or_ac, aircraft_dir, fg_root)
            if p:
                load(p, m2, t2, prefix, level)
            else:
                warnings.append("missing geometry %s" % geo)
        if level >= depth:
            return
        for sub in root.findall("model"):
            ref = (sub.findtext("path") or "").strip()
            name = (sub.findtext("name") or Path(ref).stem or "model").strip()
            if INTERIOR.search(name) or INTERIOR.search(ref):
                skipped += 1
                continue
            if EFFECTS.search(name) or EFFECTS.search(ref):
                skipped_fx.append(name)
                continue
            p = resolve_fg_path(ref, xml_or_ac, aircraft_dir, fg_root) if ref else None
            if not p:
                continue
            sx, sy, sz, sro, spi, she = _offsets(sub)
            ms = _rot(sro, spi, she)
            ms = tuple(tuple(sum(m2[r][k] * ms[k][c] for k in range(3)) for c in range(3)) for r in range(3))
            load(p, ms, _apply(m2, t2, (sx, sy, sz)), name, level + 1)

    load(Path(path), ident, (0.0, 0.0, 0.0), "", 0)
    return {"parts": parts, "files": files, "textures": sorted(textures), "missing_textures": sorted(missing),
            "warnings": warnings, "model_xml": str(path), "skipped_interior": skipped, "skipped_effects": skipped_fx}


def find_pivot(parts: dict):
    """(pivot_x, ground_z, gear) from the model: the ground is the lowest point; the wheels are the points within
    5 cm of it. Tricycle: the mains are the aft group (pitch-up pivots about them). Taildragger: the aft group
    sits near the tail, so the mains are the forward group and the plane is already tail-down."""
    pts = [p for ps in parts.values() for p in ps]
    if not pts:
        raise ValueError("the model has no geometry")
    zmin = min(p[2] for p in pts)
    low = sorted(p[0] for p in pts if p[2] <= zmin + 0.05)
    xmin, xmax = min(p[0] for p in pts), max(p[0] for p in pts)
    length = max(1e-6, xmax - xmin)
    groups = [[low[0]]]
    for x in low[1:]:
        if x - groups[-1][-1] > 0.15 * length:
            groups.append([x])
        else:
            groups[-1].append(x)
    centres = [sum(g) / len(g) for g in groups]

    def ground_at(g):                            # the ground line runs through the mains' own lowest point
        return min(p[2] for p in pts if g[0] - 0.02 <= p[0] <= g[-1] + 0.02 and p[2] <= zmin + 0.05)
    if len(centres) == 1:
        return centres[0], zmin, "one ground contact group (check the pivot by hand)"
    aft = centres[-1]
    if (aft - xmin) / length > 0.8:              # aft contact near the tail: tail wheel
        return centres[-2], ground_at(groups[-2]), "taildragger (mains ahead of the tail wheel)"
    return aft, ground_at(groups[-1]), "tricycle (mains behind the nose wheel)"


def _pitch(p, deg, px, pz):
    a = math.radians(deg)
    dx, dz = p[0] - px, p[2] - pz
    return (px + dx * math.cos(a) + dz * math.sin(a), p[1], pz - dx * math.sin(a) + dz * math.cos(a))


def ground_test(parts: dict, angles=None, pivot_x=None, ground_z=None):
    """Pitch nose-up about the main-wheel contact; -> {pivot_x, ground_z, gear, rows, strike_deg, strike_part}.
    rows: [{deg, clearance {part: metres}, first, below [parts]}]. Clearance is measured from the ground line
    through the main-wheel contact; wheel and gear parts at the pivot are expected to stay at 0."""
    angles = sorted(set(DEFAULT_ANGLES if angles is None else angles))
    auto_x, auto_z, gear = find_pivot(parts)
    px = auto_x if pivot_x is None else pivot_x
    pz = auto_z if ground_z is None else ground_z
    rows = []
    for deg in angles:
        clear = {name: round(min(_pitch(p, deg, px, pz)[2] for p in pts) - pz, 3)
                 for name, pts in parts.items() if pts}
        order = sorted(clear.items(), key=lambda kv: kv[1])
        below = [n for n, z in order if z < -GROUND_EPS and not WHEELISH.search(n)]
        rows.append({"deg": deg, "clearance": clear, "first": order[0][0] if order else "",
                     "below": below})
    strike_deg, strike_part = tail_strike(parts, px, pz)
    return {"pivot_x": round(px, 3), "ground_z": round(pz, 3), "gear": gear, "rows": rows,
            "strike_deg": strike_deg, "strike_part": strike_part}


def tail_strike(parts, px, pz, limit=30.0):
    """The smallest nose-up angle (0.1° steps, then bisection to 0.01°) at which a part that is not a wheel or
    gear part goes below the ground: (degrees, part), or (None, '') if none does by `limit`."""
    def hit(deg):
        for name, pts in parts.items():
            if WHEELISH.search(name):
                continue
            if min(_pitch(p, deg, px, pz)[2] for p in pts) - pz < -GROUND_EPS:
                return name
        return ""
    if hit(0.0):
        return 0.0, hit(0.0)
    lo, step = 0.0, 0.5
    while lo < limit:
        hi = min(limit, lo + step)
        if hit(hi):
            for _ in range(12):
                mid = (lo + hi) / 2
                if hit(mid):
                    hi = mid
                else:
                    lo = mid
            return round(hi, 2), hit(hi)
        lo = hi
    return None, ""


def side_view_png(parts, out_path, angles, px, pz, width=1100, row_h=None):
    """Side views (x aft to the right, z up) at each angle; red = below the ground, blue = clear. Pillow only."""
    from PIL import Image, ImageDraw
    angles = list(angles)
    allp = [p for ps in parts.values() for p in ps]
    xmin, xmax = min(p[0] for p in allp), max(p[0] for p in allp)
    zmin, zmax = min(p[2] for p in allp), max(p[2] for p in allp)
    span = max(xmax - xmin, 1e-6)
    margin = 0.25 * span
    scale = (width - 140) / (span + 2 * margin)
    if row_h is None:                       # tall enough for the whole model pitched to the last angle, plus labels
        reach = max(abs(p[2] - pz) + abs(p[0] - px) * math.sin(math.radians(max(angles or [0]))) for p in allp)
        row_h = int(max(150, (reach + 0.4) * scale + 40))
    img = Image.new("RGB", (width, row_h * len(angles)), (12, 20, 28))
    d = ImageDraw.Draw(img)
    for r, deg in enumerate(angles):
        y0 = r * row_h
        low_reach = max(0.0, -min(_pitch(p, deg, px, pz)[2] - pz for p in allp))
        gy = y0 + row_h - 20 - int(low_reach * scale)
        d.line([(120, gy), (width - 10, gy)], fill=(120, 140, 150), width=1)
        d.text((10, y0 + 10), "%g° nose up" % deg, fill=(220, 230, 235))
        bad = []
        for name, pts in parts.items():
            pv = [_pitch(p, deg, px, pz) for p in pts[::max(1, len(pts) // 1500)]]
            low = min(q[2] for q in pv) - pz < -GROUND_EPS and not WHEELISH.search(name)
            if low:
                bad.append(name)
            col = (230, 80, 70) if low else (90, 160, 230)
            for q in pv:
                X = 120 + (q[0] - xmin + margin) * scale
                Y = gy - (q[2] - pz) * scale
                if y0 <= Y <= y0 + row_h:
                    d.point((X, Y), fill=col)
        d.text((10, y0 + 28), ("strikes: " + ", ".join(bad[:2])) if bad else "clear", fill=(230, 80, 70) if bad else (110, 200, 150))
        PX = 120 + (px - xmin + margin) * scale
        d.ellipse([PX - 3, gy - 3, PX + 3, gy + 3], outline=(240, 200, 90))
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    img.save(out_path)
    return str(out_path)


def model_stats(model: dict) -> dict:
    parts = model["parts"]
    allp = [p for ps in parts.values() for p in ps]
    if not allp:
        return {"parts": 0, "vertices": 0}
    xs, ys, zs = [p[0] for p in allp], [p[1] for p in allp], [p[2] for p in allp]
    return {"parts": len(parts), "vertices": len(allp), "files": len(model["files"]),
            "length_m": round(max(xs) - min(xs), 2), "span_m": round(max(ys) - min(ys), 2),
            "height_m": round(max(zs) - min(zs), 2), "textures": len(model["textures"]),
            "missing_textures": model["missing_textures"], "warnings": model["warnings"],
            "skipped_interior": model["skipped_interior"], "skipped_effects": len(model.get("skipped_effects", []))}
