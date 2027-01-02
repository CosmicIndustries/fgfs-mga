#!/usr/bin/env python3
"""Draw an airport's real taxiways, ramps, painted lines and signs over FlightGear's own airport ground.

Why: FlightGear's ground at KEZM (TerraSync Terrain/w090n30/w084n32/KEZM.btg.gz) was built on 2013-10-18 from
the 2013 airport file: one parallel taxiway about 32 m west of the real A, one connector, no B, no C, D, E or G,
no ramps and no hangar aprons (read on the board, 2027-01-02). Rebuilding FlightGear's terrain needs TerraGear
and its whole data set; this draws the 2023 Scenery Gateway layout (source/KEZM.apt.dat, checked against the
FAA diagram) as one flat model lying on FlightGear's own ground instead, and covers the old stray taxiway with
grass. Heights come from FlightGear's terrain through fgelev, so nothing floats or sinks.

  pavement_overlay.py build SOURCE.apt.dat ICAO --out SCENERY_DIR --fg-root DIR --fg-scenery DIRS
  pavement_overlay.py build SOURCE.apt.dat ICAO --out DIR --flat ELEV_M      (tests: flat ground, no fgelev)
  ... build ... --if-needed      do nothing when the same source, ground and version made it already
  pavement_overlay.py remove ICAO --out SCENERY_DIR

Writes Objects/<tile>/fgfs-mga-ICAO-pavement.{ac,xml} and the tile's STG lines between
"# fgfs-mga airport overlay begin/end" markers (anything else in that STG is kept). Standard library only.
GPL-2.0-or-later, Cosmic Industries LLC. Textures and effects are FlightGear's own (fgdata, GPL-2.0).
"""
import argparse, glob, gzip, json, math, os, re, shutil, struct, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from earcut import earcut, area_error   # noqa: E402

VERSION = "1.0.0"
EQURAD, FLATTENING = 6378137.0, 298.257223563
BEGIN, END = "# fgfs-mga airport overlay begin", "# fgfs-mga airport overlay end"
LIFT = {"grass": 0.02, "pavement": 0.06, "line": 0.09}      # metres above FlightGear's ground
MAX_EDGE = 18.0                                               # metres: triangles this long follow the ground
# apt.dat 1100/1200 line codes -> FlightGear line texture, width (m), repeat length along the line (m).
# 51-64 are 1-14 with a black border. Widths from FAA AC 150/5340-1M (6 in lines, hold bars 6 in with 6 in gaps).
LINES = {1: ("lf_sng_solid_yellow", 0.30, 2.0), 2: ("lf_sng_broken_yellow", 0.30, 6.0),
         3: ("lf_dbl_solid_yellow", 0.50, 2.0), 4: ("lf_runway_hold", 1.05, 1.8),
         5: ("lf_other_hold", 0.50, 1.8), 6: ("lf_ils_hold", 1.05, 3.0),
         7: ("lf_safetyzone_centerline", 0.80, 6.0), 8: ("lf_sng_lane_queue", 0.30, 3.0),
         9: ("lf_dbl_lane_queue", 0.50, 3.0), 10: ("lf_sng_broken_yellow", 0.45, 6.0),
         20: ("lf_sng_solid_white", 0.30, 2.0), 21: ("lf_checkerboard_white", 0.60, 1.2),
         22: ("lf_broken_white", 0.30, 6.0), 24: ("lf_sng_solid_white", 0.15, 2.0)}
BORDER = {1, 2, 3, 4, 5, 6, 7, 8, 9}                          # codes with a *_border texture (51..59)
SURFACES = {"asphalt": "pa_tiedown", "concrete": "pc_tiedown"}


def surface_kind(code):
    """apt.dat surface code -> asphalt, concrete or None (grass, dirt, water, transparent: not drawn)."""
    if code == 1 or 20 <= code <= 38:
        return "asphalt"
    if code == 2 or 50 <= code <= 57:
        return "concrete"
    return None


# ---------------------------------------------------------------- apt.dat
def airport_rows(path, icao):
    opener = gzip.open if path.endswith(".gz") else open
    rows, inside = [], False
    with opener(path, "rt", encoding="latin-1") as f:
        for ln in f:
            t = ln.split()
            if not t:
                continue
            if t[0] in ("1", "16", "17") and len(t) >= 5:
                if inside:
                    break
                inside = t[4] == icao
                continue
            if inside:
                rows.append(t)
    if not rows:
        raise SystemExit("%s not found in %s" % (icao, path))
    return rows


def _node(t):
    code = t[0]
    lat, lon = float(t[1]), float(t[2])
    if code in ("112", "114", "116"):
        ctrl, extra = (float(t[3]), float(t[4])), t[5:]
    else:
        ctrl, extra = None, t[3:]
    codes = [int(c) for c in extra if re.fullmatch(r"\d+", c)]
    return {"p": (lat, lon), "c": ctrl, "lines": [c for c in codes if c < 100]}


def parse(rows):
    """Pavement areas [(kind, [ring, ...])], painted chains [[node, ...]] (closed ones repeat the first
    node at the end), signs [(lat, lon, heading, size, text)], the datum (lat, lon) and field elevation (m)."""
    pavements, chains, signs = [], [], []
    datum, elev_m = None, None
    cur_kind, rings, ring, chain_mode = None, None, None, None
    for t in rows:
        c = t[0]
        if c in ("110", "120", "130"):
            chain_mode = c
            ring = []
            if c == "110":
                rings = [ring]
                pavements.append((surface_kind(int(t[1])), rings))
            elif c == "120":
                rings = [ring]
                chains.append(rings)
            else:
                rings = None
            continue
        if c in ("111", "112", "113", "114", "115", "116") and chain_mode in ("110", "120"):
            n = _node(t)
            ring.append(n)
            if c in ("113", "114"):                  # closes this ring
                ring.append(dict(ring[0], closing=True))
                ring = []
                if chain_mode == "110":
                    rings.append(ring)
            elif c in ("115", "116"):                # ends this chain
                ring = []
            continue
        chain_mode = None if c not in ("111", "112", "113", "114", "115", "116") else chain_mode
        if c == "20" and len(t) >= 7:
            signs.append((float(t[1]), float(t[2]), float(t[3]), int(t[5]), " ".join(t[6:])))
        elif c == "1302" and len(t) >= 3 and t[1] in ("datum_lat", "datum_lon"):
            datum = (float(t[2]), datum[1] if datum else None) if t[1] == "datum_lat" else (datum[0] if datum else None, float(t[2]))
    pavements = [(k, [r for r in rs if len(r) >= 3]) for k, rs in pavements]
    chains = [r for rs in chains for r in rs if len(r) >= 2]
    return pavements, chains, signs, datum


def _bez(p0, c0, c1, p1, n):
    pts = []
    for k in range(1, n + 1):
        s = k / n
        if c0 is None and c1 is None:
            pts.append((p0[0] + (p1[0] - p0[0]) * s, p0[1] + (p1[1] - p0[1]) * s))
        elif c0 is None or c1 is None:
            c = c0 or c1
            a, b, d = (1 - s) ** 2, 2 * (1 - s) * s, s * s
            pts.append((a * p0[0] + b * c[0] + d * p1[0], a * p0[1] + b * c[1] + d * p1[1]))
        else:
            a, b, cc, d = (1 - s) ** 3, 3 * (1 - s) ** 2 * s, 3 * (1 - s) * s * s, s ** 3
            pts.append((a * p0[0] + b * c0[0] + cc * c1[0] + d * p1[0], a * p0[1] + b * c0[1] + cc * c1[1] + d * p1[1]))
    return pts


def expand(nodes, local):
    """A chain of apt.dat nodes -> [(e, n, codes of the stretch that starts here)], curves sampled about every
    2 m. X-Plane's rule: a node's control point shapes the curve leaving it, and its mirror the curve arriving."""
    out = []
    P = [local.en(*n["p"]) for n in nodes]
    C = [local.en(*n["c"]) if n["c"] else None for n in nodes]
    out.append((P[0][0], P[0][1], nodes[0]["lines"]))
    for i in range(len(nodes) - 1):
        c0 = C[i]
        c1 = (2 * P[i + 1][0] - C[i + 1][0], 2 * P[i + 1][1] - C[i + 1][1]) if C[i + 1] else None
        d = math.dist(P[i], P[i + 1])
        steps = 1 if (c0 is None and c1 is None) else max(2, min(40, int(d / 2)))
        for k, (e, n) in enumerate(_bez(P[i], c0, c1, P[i + 1], steps)):
            codes = nodes[i + 1]["lines"] if k == steps - 1 else nodes[i]["lines"]
            out.append((e, n, codes))
    return out


# ---------------------------------------------------------------- frame and ground
class Local:
    """East/north metres around an anchor (the same frame as fgfs-mga-buildings)."""
    def __init__(self, lat, lon):
        self.lat, self.lon = lat, lon
        e2 = (1 / FLATTENING) * (2 - 1 / FLATTENING)
        s = math.sin(math.radians(lat))
        self.r1 = EQURAD * (1 - e2) / (1 - e2 * s * s) ** 1.5
        self.r2 = EQURAD / math.sqrt(1 - e2 * s * s)
        self.cos = math.cos(math.radians(lat))

    def en(self, lat, lon):
        return (self.r2 * math.radians(lon - self.lon) * self.cos, self.r1 * math.radians(lat - self.lat))

    def latlon(self, e, n):
        return (self.lat + math.degrees(n / self.r1), self.lon + math.degrees(e / (self.r2 * self.cos)))


def horizon_drop(e, n):
    d2 = e * e + n * n
    return EQURAD - math.sqrt(EQURAD * EQURAD - d2)


def find_fgelev():
    home = os.path.expanduser("~")
    for c in (os.environ.get("FGELEV", ""), shutil.which("fgelev") or "",
              os.path.join(home, "builds/flightgear/build/utils/fgelev/fgelev")):
        if c and os.access(c, os.X_OK):
            return c
    return None


def fgelev_heights(latlons, fg_root, scenery):
    exe = find_fgelev()
    if not exe:
        raise SystemExit("fgelev not found (set FGELEV=/path/to/fgelev)")
    inp = "".join("%d %.9f %.9f\n" % (i, lo, la) for i, (la, lo) in enumerate(latlons))
    env = dict(os.environ, FG_ROOT=fg_root, FG_SCENERY=scenery)
    p = subprocess.run([exe, "--expire", "1000000", "--fg-root", fg_root, "--fg-scenery", scenery],
                       input=inp, capture_output=True, text=True, env=env)
    out = {}
    for line in p.stdout.splitlines():
        m = re.match(r"\s*(\d+):\s*(-?[0-9.eE+-]+)", line)
        if m:
            out[int(m.group(1))] = float(m.group(2))
    hs = [out.get(i) for i in range(len(latlons))]
    hs = [None if h is None or h <= -999 else h for h in hs]
    if not any(h is not None for h in hs):
        raise SystemExit("fgelev found no terrain here; is this airport's TerraSync tile downloaded? (%s)"
                         % (p.stderr or "")[-300:])
    found = [(i, h) for i, h in enumerate(hs) if h is not None]
    for i, h in enumerate(hs):                      # a miss takes the nearest found height
        if h is None:
            la, lo = latlons[i]
            hs[i] = min(found, key=lambda f: (latlons[f[0]][0] - la) ** 2 + (latlons[f[0]][1] - lo) ** 2)[1]
    return hs, len(latlons) - len(found)


# ---------------------------------------------------------------- old FlightGear airport ground (BTG)
def read_btg_tris(path):
    """Triangles of a FlightGear BTG by material, as (lat, lon) corners."""
    d = gzip.open(path).read()
    o = 0

    def rd(fmt):
        nonlocal o
        v = struct.unpack_from("<" + fmt, d, o)
        o += struct.calcsize("<" + fmt)
        return v
    ver = rd("HHI")[0]
    nobj = rd("H")[0] if ver < 10 else rd("I")[0]
    centre, verts, tris = None, [], {}
    for _ in range(nobj):
        otype, nprop, nelem = rd("BHH") if ver < 10 else rd("BII")
        mat, idx = None, 1
        for _ in range(nprop):
            pt, nb = rd("BI")
            pd = d[o:o + nb]
            o += nb
            if pt == 0:
                mat = pd.decode()
            elif pt == 1:
                idx = pd[0]
        for _ in range(nelem):
            nb = rd("I")[0]
            ed = d[o:o + nb]
            o += nb
            if otype == 0:
                centre = struct.unpack_from("<ddd", ed)
            elif otype == 1:
                verts = [struct.unpack_from("<fff", ed, i) for i in range(0, nb - nb % 12, 12)]
            elif otype == 10:
                sz = 2 if ver < 10 else 4
                step = bin(idx).count("1") * sz
                f = "<H" if sz == 2 else "<I"
                tris.setdefault(mat, []).extend(struct.unpack_from(f, ed, i)[0] for i in range(0, nb, step))
    a, e2 = EQURAD, (1 / FLATTENING) * (2 - 1 / FLATTENING)

    def geod(v):
        x, y, z = centre[0] + v[0], centre[1] + v[1], centre[2] + v[2]
        lon = math.degrees(math.atan2(y, x))
        p = math.hypot(x, y)
        lat = math.atan2(z, p * (1 - e2))
        for _ in range(5):
            N = a / math.sqrt(1 - e2 * math.sin(lat) ** 2)
            lat = math.atan2(z + e2 * N * math.sin(lat), p)
        return (math.degrees(lat), lon)
    return {m: [geod(verts[i]) for i in ids] for m, ids in tris.items()}


def find_airport_btg(icao, scenery, lat, lon):
    def tile_dir(la, lo):
        a, b = math.floor(lo / 10) * 10, math.floor(la / 10) * 10
        return "%s%03d%s%02d/%s%03d%s%02d" % ("w" if a < 0 else "e", abs(a), "s" if b < 0 else "n", abs(b),
                                              "w" if math.floor(lo) < 0 else "e", abs(math.floor(lo)),
                                              "s" if math.floor(la) < 0 else "n", abs(math.floor(la)))
    for root in scenery.split(os.pathsep):
        p = os.path.join(root, "Terrain", tile_dir(lat, lon), icao + ".btg.gz")
        if os.path.exists(p):
            return p
    return None


# ---------------------------------------------------------------- meshes
def in_poly(x, y, ring):
    inside, j = False, len(ring) - 1
    for i in range(len(ring)):
        xi, yi = ring[i]; xj, yj = ring[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def densify(ring, step):
    out = []
    for i in range(len(ring)):
        a, b = ring[i], ring[(i + 1) % len(ring)]
        k = max(1, int(math.ceil(math.dist(a, b) / step)))
        out += [(a[0] + (b[0] - a[0]) * s / k, a[1] + (b[1] - a[1]) * s / k) for s in range(k)]
    return out


def split_long(pts, tris, limit):
    """Cut triangles until no edge is longer than limit, sharing midpoints so neighbours meet."""
    mid = {}

    def m(a, b):
        k = (min(a, b), max(a, b))
        if k not in mid:
            pts.append(((pts[a][0] + pts[b][0]) / 2, (pts[a][1] + pts[b][1]) / 2))
            mid[k] = len(pts) - 1
        return mid[k]
    todo, done = list(tris), []
    while todo:
        a, b, c = todo.pop()
        ed = [(math.dist(pts[a], pts[b]), 0), (math.dist(pts[b], pts[c]), 1), (math.dist(pts[c], pts[a]), 2)]
        L, w = max(ed)
        if L <= limit:
            done.append((a, b, c))
            continue
        if w == 0:
            x = m(a, b); todo += [(a, x, c), (x, b, c)]
        elif w == 1:
            x = m(b, c); todo += [(a, b, x), (a, x, c)]
        else:
            x = m(c, a); todo += [(a, b, x), (x, b, c)]
    return done


def pavement_mesh(rings):
    """Outer ring + holes (e, n lists) -> points, triangles (counter-clockwise seen from above)."""
    rings = [densify(r, MAX_EDGE) for r in rings]
    flat, holes = [], []
    for k, r in enumerate(rings):
        if k:
            holes.append(len(flat) // 2)
        for e, n in r:
            flat += [e, n]
    idx = earcut(flat, holes)
    err = area_error(flat, holes, idx)
    pts = [(flat[i], flat[i + 1]) for i in range(0, len(flat), 2)]
    tris = []
    for i in range(0, len(idx), 3):
        a, b, c = idx[i], idx[i + 1], idx[i + 2]
        cross = (pts[b][0] - pts[a][0]) * (pts[c][1] - pts[a][1]) - (pts[b][1] - pts[a][1]) * (pts[c][0] - pts[a][0])
        tris.append((a, b, c) if cross > 0 else (a, c, b))
    return pts, split_long(pts, tris, MAX_EDGE), err


def line_strips(chain_pts):
    """Runs of one line code -> (code, [(e, n)...]). A node's codes paint the stretch that leaves it."""
    runs = []
    for i in range(len(chain_pts) - 1):
        e0, n0, codes = chain_pts[i]
        e1, n1, _ = chain_pts[i + 1]
        for code in codes:
            base = code - 50 if 51 <= code <= 64 else code
            if base not in LINES:
                continue
            key = (base, code != base)
            if runs and runs[-1][0] == key and runs[-1][2] == i:
                runs[-1][1].append((e1, n1)); runs[-1][2] = i + 1
            else:
                runs.append([key, [(e0, n0), (e1, n1)], i + 1])
    return [(k, pts) for k, pts, _ in runs if len(pts) >= 2]


def strip_quads(pts, width):
    """A strip of the given width along pts -> corner points (left, right per point) and lengths along."""
    half = width / 2
    out, along = [], [0.0]
    for i in range(1, len(pts)):
        along.append(along[-1] + math.dist(pts[i - 1], pts[i]))
    for i, (e, n) in enumerate(pts):
        a = pts[max(0, i - 1)]; b = pts[min(len(pts) - 1, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        L = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / L, dx / L
        if 0 < i < len(pts) - 1:                     # mitre, capped at twice the width
            d1 = (pts[i][0] - a[0], pts[i][1] - a[1]); d2 = (b[0] - pts[i][0], b[1] - pts[i][1])
            l1, l2 = math.hypot(*d1) or 1.0, math.hypot(*d2) or 1.0
            c = max(0.5, (d1[0] * d2[0] + d1[1] * d2[1]) / (l1 * l2) * 0.5 + 0.5)
            half_i = min(half / math.sqrt(c), width)
        else:
            half_i = half
        out.append(((e + nx * half_i, n + ny * half_i), (e - nx * half_i, n - ny * half_i)))
    return out, along


# ---------------------------------------------------------------- build
def sha(path):
    import hashlib
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 16), b""):
            h.update(b)
    return h.hexdigest()


def stamp_for(src, icao, scenery, datum, flat, shift):
    old = find_airport_btg(icao, scenery, *datum) if scenery else None
    return {"version": VERSION, "source": sha(src), "old_btg": sha(old) if old else None,
            "flat": flat, "shift": list(shift)}


def build(src, icao, out_root, fg_root=None, scenery=None, flat=None, shift=(0.0, 0.0), if_needed=False):
    rows = airport_rows(src, icao)
    pavements, chains, signs, datum = parse(rows)
    if not datum or None in datum:
        raise SystemExit("no datum in %s for %s" % (src, icao))
    anchor_ll = (datum[0] + shift[0], datum[1] + shift[1])
    local = Local(*datum)
    d = os.path.join(out_root, "Objects", tile_path(*anchor_ll))
    stem = "fgfs-mga-%s-pavement" % icao
    stamp = stamp_for(src, icao, scenery, datum, flat, shift)
    if if_needed:
        try:
            prev = json.load(open(os.path.join(d, stem + ".json")))
            if prev.get("stamp") == stamp and os.path.exists(os.path.join(d, stem + ".ac")):
                prev["skipped"] = True
                return prev
        except (OSError, ValueError):
            pass
    report = {"pavements": 0, "triangles": 0, "lines": 0, "signs": len(signs), "covered_old": 0,
              "worst_area_error": 0.0, "ground_misses": 0}
    parts = {}                                   # part name -> (texture, kind, points, tris, uvs)

    def add(name, tex, kind, pts, tris, uvs):
        P = parts.setdefault(name, (tex, kind, [], [], []))
        base = len(P[2])
        P[2].extend(pts); P[4].extend(uvs)
        P[3].extend((a + base, b + base, c + base) for a, b, c in tris)

    new_outers = []
    for kind, rings in pavements:
        if kind is None:
            continue
        ring_en = [[(e, n) for e, n, _ in expand(r, local)][:-1] for r in rings]
        ring_en = [r for r in ring_en if len(r) >= 3]
        if not ring_en:
            continue
        pts, tris, err = pavement_mesh(ring_en)
        report["worst_area_error"] = max(report["worst_area_error"], err)
        report["pavements"] += 1
        report["triangles"] += len(tris)
        add("pavement-" + kind, SURFACES[kind], "pavement", pts, tris, [(e / 30.0, n / 30.0) for e, n in pts])
        new_outers.append(ring_en[0])
        # pavement edge markings live on the rings too
        for r in rings:
            chains.append(r)
    for ch in chains:
        for (code, border), spts in line_strips(expand(ch, local)):
            tex, width, period = LINES[code]
            if border and code in BORDER:
                tex = tex + "_border"
            quads, along = strip_quads(spts, width)
            pts, tris, uvs = [], [], []
            for i, (l, r) in enumerate(quads):
                pts += [l, r]
                uvs += [(0.0, along[i] / period), (1.0, along[i] / period)]
                if i:
                    a, b, c, q = 2 * i - 2, 2 * i - 1, 2 * i, 2 * i + 1
                    tris += [(a, b, q), (a, q, c)]
            fixed = []
            for a, b, c in tris:                     # counter-clockwise from above
                cr = (pts[b][0] - pts[a][0]) * (pts[c][1] - pts[a][1]) - (pts[b][1] - pts[a][1]) * (pts[c][0] - pts[a][0])
                fixed.append((a, b, c) if cr > 0 else (a, c, b))
            add("line-" + tex, tex, "line", pts, fixed, uvs)
            report["lines"] += 1
    # the 2013 taxiway FlightGear still draws: grass over it where the real pavement isn't
    old = None
    if scenery:
        old = find_airport_btg(icao, scenery, *datum)
    if flat is None and not old and shift == (0.0, 0.0):
        # no airport tile yet (a first flight there downloads it): fgelev would answer sea level, and the
        # pavement would sit under the ground, so make nothing and try again next flight
        raise SystemExit("%s taxiways and ramps: FlightGear's scenery for %s isn't downloaded yet; "
                         "they're drawn on the next flight after it is" % (icao, icao))
    if old:
        tris_ll = read_btg_tris(old)
        pts, tris = [], []
        for mat in ("pa_tiedown", "lf_dbl_solid_yellow", "lf_runway_hold"):
            ll = tris_ll.get(mat, [])
            for i in range(0, len(ll) - 2, 3):
                base = len(pts)
                pts += [local.en(*ll[i]), local.en(*ll[i + 1]), local.en(*ll[i + 2])]
                a, b, c = base, base + 1, base + 2
                cr = (pts[b][0] - pts[a][0]) * (pts[c][1] - pts[a][1]) - (pts[b][1] - pts[a][1]) * (pts[c][0] - pts[a][0])
                tris.append((a, b, c) if cr > 0 else (a, c, b))
        tris = split_long(pts, tris, 6.0)
        keep = []
        for a, b, c in tris:
            cx = (pts[a][0] + pts[b][0] + pts[c][0]) / 3; cy = (pts[a][1] + pts[b][1] + pts[c][1]) / 3
            if not any(in_poly(cx, cy, r) for r in new_outers):
                keep.append((a, b, c))
        report["covered_old"] = len(keep)
        add("grass-cover", "grass_rwy", "grass", pts, keep, [(e / 20.0, n / 20.0) for e, n in pts])
    # heights: every vertex on FlightGear's ground
    allpts = [(name, i) for name, P in parts.items() for i in range(len(P[2]))]
    lls = [local.latlon(*parts[name][2][i]) for name, i in allpts]
    lls = [(la + shift[0], lo + shift[1]) for la, lo in lls]
    if flat is not None:
        hs = [flat] * len(lls)
    else:
        hs, report["ground_misses"] = fgelev_heights(lls, fg_root, scenery)
    aelev = sum(hs) / len(hs)
    H = {}
    for (name, i), h in zip(allpts, hs):
        e, n = parts[name][2][i]
        H[(name, i)] = h - aelev - horizon_drop(e, n) + LIFT[parts[name][1]]
    # write
    tile = tile_index(*anchor_ll)
    os.makedirs(d, exist_ok=True)
    report["textures"] = sorted({P[0] + ".png" for P in parts.values()})
    copy_textures(d, {P[0] for P in parts.values()}, fg_root)
    write_ac(os.path.join(d, stem + ".ac"), parts, H)
    write_xml(os.path.join(d, stem + ".xml"), stem + ".ac", parts)
    lines = ["OBJECT_STATIC %s.xml %.7f %.7f %.2f 0" % (stem, anchor_ll[1], anchor_ll[0], aelev)]
    sign_hs = [flat] * len(signs) if flat is not None else (
        fgelev_heights([(s[0] + shift[0], s[1] + shift[1]) for s in signs], fg_root, scenery)[0] if signs else [])
    for (la, lo, hdg, size, text), h in zip(signs, sign_hs):
        lines.append("OBJECT_SIGN %s %.7f %.7f %.2f %.1f %d" % (text, lo + shift[1], la + shift[0], h, hdg, size))
    put_stg(os.path.join(d, "%d.stg" % tile), lines)
    report.update({"tile": tile, "dir": d, "field_elev_m": round(aelev, 2), "old_btg": old, "stamp": stamp})
    with open(os.path.join(d, stem + ".json"), "w") as f:
        json.dump(report, f, indent=1, default=str)
    return report


def tile_index(lat, lon):
    """FlightGear's SGBucket index for a point (simgear/bucket/newbucket.cxx): tiles 1/8 degree tall, and as
    wide as the latitude band allows."""
    a = abs(lat)
    span = (0.125 if a < 22 else 0.25 if a < 62 else 0.5 if a < 76 else 1.0 if a < 83 else 2.0 if a < 86
            else 4.0 if a < 88 else 8.0 if a < 89 else 360.0)
    lon_floor, lat_floor = math.floor(lon), math.floor(lat)
    x = int((lon - lon_floor) / span)
    y = int((lat - lat_floor) * 8)
    return ((lon_floor + 180) << 14) + ((lat_floor + 90) << 6) + (y << 3) + x


def tile_path(lat, lon):
    a, b = math.floor(lon / 10) * 10, math.floor(lat / 10) * 10
    lo, la = math.floor(lon), math.floor(lat)
    return "%s%03d%s%02d/%s%03d%s%02d" % ("w" if a < 0 else "e", abs(a), "s" if b < 0 else "n", abs(b),
                                          "w" if lo < 0 else "e", abs(lo), "s" if la < 0 else "n", abs(la))


def put_stg(stg, lines):
    keep, skip = [], False
    if os.path.exists(stg):
        for l in open(stg):
            if l.strip() == BEGIN:
                skip = True
            elif l.strip() == END:
                skip = False
            elif not skip:
                keep.append(l if l.endswith("\n") else l + "\n")
    body = keep + ([BEGIN + "\n"] + [l + "\n" for l in lines] + [END + "\n"] if lines else [])
    if body:
        with open(stg + ".part", "w") as f:
            f.writelines(body)
        os.replace(stg + ".part", stg)
    elif os.path.exists(stg):
        os.remove(stg)


def copy_textures(d, names, fg_root):
    """FlightGear's own runway textures next to the model (an .ac model finds textures in its own folder)."""
    roots = [fg_root] if fg_root else []
    roots += [os.environ.get("FG_ROOT", "")]
    for name in sorted(names):
        dst = os.path.join(d, name + ".png")
        for r in roots:
            srcp = os.path.join(r, "Textures", "Runway", name + ".png") if r else ""
            if srcp and os.path.exists(srcp):
                if not os.path.exists(dst) or sha(dst) != sha(srcp):
                    shutil.copyfile(srcp, dst + ".part")
                    os.replace(dst + ".part", dst)
                break


def write_ac(path, parts, H):
    """AC3D as osm2city and fgfs-mga-buildings write it: (-north, height, -east)."""
    names = sorted(parts)
    with open(path + ".part", "w") as f:
        f.write("AC3Db\n")
        for _ in names:
            f.write('MATERIAL "m" rgb 1 1 1  amb 1 1 1  emis 0 0 0  spec 0 0 0  shi 0  trans 0\n')
        f.write('OBJECT world\nkids %d\n' % len(names))
        for k, name in enumerate(names):
            tex, kind, pts, tris, uvs = parts[name]
            f.write('OBJECT poly\nname "%s"\ntexture "%s.png"\n' % (name, tex))
            f.write("numvert %d\n" % len(pts))
            f.writelines("%.3f %.3f %.3f\n" % (-n, H[(name, i)], -e) for i, (e, n) in enumerate(pts))
            tris = [t for t in tris if len(set(t)) == 3 and abs(
                (pts[t[1]][0] - pts[t[0]][0]) * (pts[t[2]][1] - pts[t[0]][1]) -
                (pts[t[1]][1] - pts[t[0]][1]) * (pts[t[2]][0] - pts[t[0]][0])) > 1e-6]
            f.write("numsurf %d\n" % len(tris))
            for a, b, c in tris:
                f.write("SURF 0x10\nmat %d\nrefs 3\n" % k)
                for v in (a, b, c):
                    f.write("%d %.4f %.4f\n" % (v, uvs[v][0], uvs[v][1]))
            f.write("kids 0\n")
    os.replace(path + ".part", path)


def write_xml(path, ac, parts):
    """A plain model wrapper. FlightGear's own line-feature effect (Effects/lfeat, which carries the polygon
    offset its airport markings use) made FlightGear 2024.1.7 crash on a model (cloud bench, 2027-01-02), so
    the model uses the default model effect and lies LIFT above the ground instead."""
    with open(path, "w") as f:
        f.write('<?xml version="1.0"?>\n<!-- made by fgfs-mga world/airports/pavement_overlay.py %s; do not edit -->\n'
                "<PropertyList>\n  <path>%s</path>\n</PropertyList>\n" % (VERSION, ac))


def remove(icao, out_root, lat, lon):
    d = os.path.join(out_root, "Objects", tile_path(lat, lon))
    try:
        texs = json.load(open(os.path.join(d, "fgfs-mga-%s-pavement.json" % icao))).get("textures", [])
    except (OSError, ValueError):
        texs = []
    for t in texs:
        if os.path.basename(t) == t and t.endswith(".png") and os.path.exists(os.path.join(d, t)):
            os.remove(os.path.join(d, t))
    for ext in (".ac", ".xml", ".json"):
        p = os.path.join(d, "fgfs-mga-%s-pavement%s" % (icao, ext))
        if os.path.exists(p):
            os.remove(p)
    put_stg(os.path.join(d, "%d.stg" % tile_index(lat, lon)), [])


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("cmd", choices=["build", "remove"])
    ap.add_argument("src_or_icao")
    ap.add_argument("icao", nargs="?")
    ap.add_argument("--out", default=os.path.expanduser("~/.fgfs/fgfs-mga-scenery"))
    ap.add_argument("--fg-root")
    ap.add_argument("--fg-scenery")
    ap.add_argument("--flat", type=float)
    ap.add_argument("--shift", type=float, nargs=2, default=(0.0, 0.0), help="bench only: move it (dlat dlon)")
    ap.add_argument("--src", help="remove: the apt.dat, for the datum")
    ap.add_argument("--if-needed", action="store_true")
    a = ap.parse_args(argv)
    if a.cmd == "build":
        if a.flat is None and not (a.fg_root and a.fg_scenery):
            raise SystemExit("build needs --fg-root and --fg-scenery (or --flat for tests)")
        r = build(a.src_or_icao, a.icao, a.out, a.fg_root, a.fg_scenery, a.flat, tuple(a.shift), a.if_needed)
        if r.get("skipped"):
            print("%s overlay: already made from the same airport file and ground; nothing to do" % a.icao)
            return
        print("%s overlay: %d pavement areas (%d triangles), %d painted lines, %d signs, %d old-taxiway pieces "
              "grassed over, field %.1f m, %d ground misses -> %s"
              % (a.icao, r["pavements"], r["triangles"], r["lines"], r["signs"], r["covered_old"],
                 r["field_elev_m"], r["ground_misses"], r["dir"]))
        if r["worst_area_error"] > 0.02:
            print("warning: a pavement area triangulated with area error %.2g" % r["worst_area_error"])
    else:
        src = a.src or os.path.join(os.path.dirname(os.path.abspath(__file__)), "source", a.src_or_icao + ".apt.dat")
        _, _, _, datum = parse(airport_rows(src, a.src_or_icao))
        remove(a.src_or_icao, a.out, *datum)
        print("%s overlay removed" % a.src_or_icao)


if __name__ == "__main__":
    main(sys.argv[1:])
