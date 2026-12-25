#!/usr/bin/env python3
"""Build the mga-wildlife add-on's FlightGear models from aircraft/wildlife/models (fgfs-mga, GPL-2.0-or-later).

python3 launcher/addons/mga-wildlife/tools/build_models.py          # write Models/
python3 launcher/addons/mga-wildlife/tools/build_models.py --check  # exit 1 if Models/ is out of date

Why a build step:
1. Axes. The source meshes are written in a z-up, x-forward, y-left frame, but SimGear's AC3D loader
   treats AC3D files as y-up (ModelRegistry.cxx ACProcessPolicy maps AC (x, y, z) to FlightGear
   (x, -z, y)), and FlightGear models point their nose along -x. Loaded as written, the sparrow and
   the dragonfly would fly on their sides and backwards. This writes AC3D-native copies that load
   upright and nose-first, and moves the animation centres and axes to match.
2. House sparrow proportions. The source sparrow is 0.257 m bill to tail; a house sparrow is about
   0.14-0.16 m long (span 0.21-0.25 m, which the source already has). The copy is shortened along
   the body (x 0.62) and the body, head and legs are slimmed (y, z 0.7). Wings keep their span.
   ENGINEERING CORRECTION from field-guide length, not a measured specimen.
3. One model file per slot. The source XML drives every sparrow's wings from one property, so all
   birds would flap in step. Each slot gets its own properties under /sim/mga-wildlife/slot/.
4. Midge swarm. A swarm is one model of 96 specks (4 mm, the size of a midge) in four groups that
   the add-on jitters; the specks are invisible past a few tens of metres, as in life.
"""
from __future__ import annotations

import argparse
import math
import random
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ground_models  # noqa: E402
import vulture_models  # noqa: E402
import eastman_models  # noqa: E402
import sea_models  # noqa: E402
import santa_models  # noqa: E402

HERE = Path(__file__).resolve().parent
ADDON = HERE.parent
REPO = ADDON.parents[2]
SRC = REPO / "aircraft" / "wildlife" / "models"
OUT = ADDON / "Models"

SLOTS = {"sparrow": 48, "dragonfly": 8, "swarm": 10, "deer": 16, "coyote": 4, "frog": 10, "tvulture": 20, "bvulture": 12,
         "hog": 16, "turkey": 20, "rabbit": 24, "egg": 6, "dolphin": 30, "whale": 8, "santa": 1}
RANGE_M = {"sparrow": 550, "dragonfly": 120, "swarm": 60,   # sparrow: a dot out to about where the eye loses it (eye-scale)
           "deer": 1500, "coyote": 1000, "frog": 40,
           "tvulture": 3500, "bvulture": 3500, "hog": 1200, "turkey": 900,     # a deer is a few pixels at 1.5 km; a frog is lost past 40 m
           "rabbit": 350, "egg": 1500,
           "dolphin": 1800, "whale": 6000, "santa": 5000}   # a whale's back and blow show from several km     # a 0.4 m rabbit is lost past about 350 m; a 0.9 m egg is meant to be seen
SPARROW_X = 0.62
SPARROW_BODY_YZ = 0.7
SPARROW_KEEP_YZ = ("SparrowWing", "SparrowPrimary", "TailFeather")


def to_ac_native(ax: float, ay: float, az: float) -> tuple[float, float, float]:
    """Authored (x fwd, y left, z up) -> AC3D-native so FlightGear sees (x aft, y right, z up).

    FlightGear (x, y, z) = (-ax, -ay, az); the loader maps AC (x, y, z) -> FG (x, -z, y), so
    AC = (FG_x, FG_z, -FG_y) = (-ax, az, ay). The map is a proper rotation: faces keep their winding.
    """
    return (-ax, az, ay)


def to_fg(ax: float, ay: float, az: float) -> tuple[float, float, float]:
    return (-ax, -ay, az)


def sparrow_scale(name: str, x: float, y: float, z: float) -> tuple[float, float, float]:
    x *= SPARROW_X
    if not name.startswith(SPARROW_KEEP_YZ):
        y *= SPARROW_BODY_YZ
        z *= SPARROW_BODY_YZ
    return x, y, z


def convert_ac(text: str, scale=None) -> tuple[str, list[str]]:
    """Return the converted text and the names of the world's direct children (the objects the
    select and range animations wrap; their children follow them)."""
    lines = text.split("\n")
    out = []
    names = []
    i = 0
    name = ""
    depth_left: list[int] = []   # children still to read at each open level
    while i < len(lines):
        line = lines[i]
        if line.startswith("OBJECT "):
            level = len(depth_left)
        if line.startswith("name "):
            name = line.split(None, 1)[1].strip().strip('"')
            if level == 1:
                names.append(name)
        if line.startswith("kids "):
            k = int(line.split()[1])
            if depth_left:
                depth_left[-1] -= 1
            if k > 0:
                depth_left.append(k)
            while depth_left and depth_left[-1] == 0:
                depth_left.pop()
        if line.startswith(("loc ", "rot ")):
            raise SystemExit("source has loc/rot; this converter only handles plain vertex lists")
        out.append(line)
        if line.startswith("numvert"):
            n = int(line.split()[1])
            for j in range(n):
                x, y, z = (float(v) for v in lines[i + 1 + j].split())
                if scale:
                    x, y, z = scale(name, x, y, z)
                out.append("%.6f %.6f %.6f" % to_ac_native(x, y, z))
            i += n
        i += 1
    return "\n".join(out), names


def fmt(v: float) -> str:
    s = "%.6f" % v
    return "0" if s in ("0.000000", "-0.000000") else s.rstrip("0").rstrip(".")


def slot_xml(kind: str, idx: int, ac_name: str, objects: list[str], anims: list[dict]) -> str:
    base = "/sim/mga-wildlife/slot/%s[%d]" % (kind, idx)
    objs = "".join("<object-name>%s</object-name>" % o for o in objects)
    parts = [
        '<?xml version="1.0"?>',
        "<!-- Generated by tools/build_models.py (fgfs-mga, GPL-2.0-or-later). Do not edit. -->",
        "<PropertyList>",
        "  <path>%s</path>" % ac_name,
        "  <animation><type>select</type>%s<condition><property>%s/visible</property></condition></animation>"
        % (objs, base),
        "  <animation><type>range</type>%s<min-m>0</min-m><max-m>%d</max-m></animation>"
        % (objs, RANGE_M[kind]),
    ]
    for a in anims:
        tag = a.get("type", "rotate")
        if tag == "rotate":
            cx, cy, cz = a["center"]
            ax, ay, az = a["axis"]
            parts.append(
                "  <animation><type>rotate</type><object-name>%s</object-name>"
                "<property>%s/%s</property><factor>%s</factor>"
                "<center><x-m>%s</x-m><y-m>%s</y-m><z-m>%s</z-m></center>"
                "<axis><x>%s</x><y>%s</y><z>%s</z></axis></animation>"
                % (a["object"], base, a["prop"], fmt(a["factor"]), fmt(cx), fmt(cy), fmt(cz),
                   fmt(ax), fmt(ay), fmt(az))
            )
        elif tag == "translate":
            ax, ay, az = a["axis"]
            parts.append(
                "  <animation><type>translate</type><object-name>%s</object-name>"
                "<property>%s/%s</property><factor>1</factor>"
                "<axis><x>%s</x><y>%s</y><z>%s</z></axis></animation>"
                % (a["object"], base, a["prop"], fmt(ax), fmt(ay), fmt(az))
            )
        elif tag == "select-obj":
            parts.append(
                "  <animation><type>select</type><object-name>%s</object-name>"
                "<condition><property>%s/%s</property></condition></animation>"
                % (a["object"], base, a["prop"])
            )
        elif tag == "frame":
            # one baked pose per frame (tools/quaternius_models.py); `extra` adds a condition such as antlers
            for k in range(a["n"]):
                objs_k = "".join("<object-name>%s_%d</object-name>" % (pre, k) for pre, _ in a["prefixes"])
                for pre, extra in a["prefixes"]:
                    cond = "<equals><property>%s/frame</property><value>%d</value></equals>" % (base, k)
                    if extra:
                        cond = "<and>%s%s</and>" % (cond, extra.replace("@", base))
                    parts.append("  <animation><type>select</type><object-name>%s_%d</object-name>"
                                 "<condition>%s</condition></animation>" % (pre, k, cond))
        elif tag == "coat":
            names = "".join("<object-name>%s_%d_%s</object-name>" % (a["prefix"], k, a["role"]) for k in range(a["n"]))
            rgb = "".join("<%s-prop>%s/%s-%s</%s-prop>" % (c, base, a["prop"], c[0], c) for c in ("red", "green", "blue"))
            parts.append("  <animation><type>material</type>%s<diffuse>%s</diffuse><ambient>%s</ambient></animation>"
                         % (names, rgb, rgb))
        elif tag == "select-objs":
            names = "".join("<object-name>%s</object-name>" % o for o in a["objects"])
            parts.append("  <animation><type>select</type>%s<condition><property>%s/%s</property></condition></animation>"
                         % (names, base, a["prop"]))
        elif tag == "select-not":
            parts.append(
                "  <animation><type>select</type><object-name>%s</object-name>"
                "<condition><not><property>%s/%s</property></not></condition></animation>"
                % (a["object"], base, a["prop"])
            )
        elif tag == "material":
            names = "".join("<object-name>%s</object-name>" % o for o in a["objects"])
            rgb = "".join("<%s-prop>%s/%s-%s</%s-prop>" % (c, base, a["prop"], c[0], c) for c in ("red", "green", "blue"))
            parts.append("  <animation><type>material</type>%s<diffuse>%s</diffuse><ambient>%s</ambient></animation>"
                         % (names, rgb, rgb))
        elif tag == "scale":
            parts.append(
                "  <animation><type>scale</type>%s<property>%s/%s</property>"
                "<x-factor>1</x-factor><y-factor>1</y-factor><z-factor>1</z-factor>"
                "<x-offset>0</x-offset><y-offset>0</y-offset><z-offset>0</z-offset></animation>"
                % (objs, base, a["prop"])
            )
    parts.append("</PropertyList>")
    return "\n".join(parts) + "\n"


def source_anims(xml_path: Path, scale_center=None) -> list[dict]:
    root = ET.parse(xml_path).getroot()
    anims = []
    for an in root.findall("animation"):
        if an.findtext("type") != "rotate":
            continue
        obj = an.findtext("object-name")
        prop = an.findtext("property")
        # /ai/models/wildlife/<species>/<wing>/<channel>  ->  <wing>/<channel>
        rel = "/".join(prop.split("/")[-2:])
        c = an.find("center")
        cx, cy, cz = (float(c.findtext(k)) for k in ("x-m", "y-m", "z-m"))
        if scale_center:
            cx, cy, cz = scale_center(obj, cx, cy, cz)
        ax_ = an.find("axis")
        axv = tuple(float(ax_.findtext(k)) for k in ("x", "y", "z"))
        anims.append({
            "object": obj, "prop": rel, "factor": float(an.findtext("factor") or 1),
            "center": to_fg(cx, cy, cz), "axis": to_fg(*axv),
        })
    return anims


def midge_swarm_ac(seed: int = 20261217) -> tuple[str, list[str]]:
    rng = random.Random(seed)
    groups = 4
    per = 24
    edge = 0.004
    out = [
        "AC3Db",
        'MATERIAL "midge" rgb 0.08 0.07 0.06 amb 0.2 0.2 0.2 emis 0 0 0 spec 0.1 0.1 0.1 shi 8 trans 0.15',
        "OBJECT world",
        "kids %d" % groups,
    ]
    names = []
    for g in range(groups):
        name = "MidgeGroup%d" % g
        names.append(name)
        verts = []
        surfs = []
        for _ in range(per):
            # Inside a unit-radius column (radius 1, height 1.6); the add-on scales it per swarm.
            while True:
                x, y, z = rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)
                if x * x + y * y + z * z <= 1:
                    break
            cx, cy, cz = x, y, 0.8 * z
            base = len(verts)
            h = edge
            tet = [(h, 0, 0), (-h / 2, h * 0.866, 0), (-h / 2, -h * 0.866, 0), (0, 0, h)]
            for (dx, dy, dz) in tet:
                verts.append(to_ac_native(cx + dx, cy + dy, cz + dz))
            for f in ((0, 1, 2), (0, 3, 1), (1, 3, 2), (2, 3, 0)):
                surfs.append([base + f[0], base + f[1], base + f[2]])
        out += ["OBJECT poly", 'name "%s"' % name, "numvert %d" % len(verts)]
        out += ["%.6f %.6f %.6f" % v for v in verts]
        out.append("numsurf %d" % len(surfs))
        for s in surfs:
            out += ["SURF 0x10", "mat 0", "refs 3"] + ["%d 0 0" % k for k in s]
        out.append("kids 0")
    return "\n".join(out) + "\n", names


CREDITS = """# Where the models come from

Generated by tools/build_models.py; do not edit.

- house-sparrow.ac, aeshna-juncea.ac: converted from aircraft/wildlife/models in this repository (see the
  provenance notes there).
- midge-swarm.ac, southern-leopard-frog.ac, turkey-vulture.ac, black-vulture.ac, feral-hog.ac,
  wild-turkey.ac, eastern-cottontail.ac, easter-egg.ac, santa-plane.ac: made by tools/build_models.py, tools/ground_models.py, tools/vulture_models.py and
  tools/eastman_models.py and tools/santa_models.py (fgfs-mga, GPL-2.0-or-later).
- bottlenose-dolphin.ac (Dolphin), great-whale.ac (Whale, recoloured per species, blow added): Quaternius,
  "Animated Fish Pack", CC0 1.0 (public domain), https://quaternius.com/packs/animatedfish.html; scaled and
  turned by tools/sea_models.py (the swimming animations are not used).
- white-tailed-deer.ac (Deer and Stag), coyote.ac (Wolf, scaled and recoloured): Quaternius, "Ultimate Animated
  Animal Pack" (July 2021), CC0 1.0 (public domain), https://quaternius.com/packs/ultimateanimatedanimals.html;
  animations posed into frames by tools/quaternius_models.py.
"""


def build() -> dict[str, str]:
    files: dict[str, str] = {}
    sp_text = (SRC / "house-sparrow" / "house-sparrow.ac").read_text()
    sp_ac, sp_names = convert_ac(sp_text, sparrow_scale)
    files["house-sparrow.ac"] = sp_ac
    # eye-scale: the add-on keeps a far bird at least the dot an eye would see (see wildlife.nas).
    # Colour swaps (Nasal/wildlife.nas BIRDS): one bird model drawn as Georgia's commonest songbirds. Each part
    # takes its colour from the slot's back-, head-, belly-, bib- and wing-r/g/b; eyes, bill and legs stay.
    wing_parts = (["SparrowWingSurface" + s for s in ("Left", "Right")]
                  + ["SparrowPrimary%s%d" % (s, k) for s in ("Left", "Right") for k in range(5)]
                  + ["SparrowTail"] + ["TailFeather%d" % k for k in range(1, 6)])
    sp_colour = [{"type": "material", "objects": ["SparrowBody"], "prop": "back"},
                 {"type": "material", "objects": ["SparrowHead"], "prop": "head"},
                 {"type": "material", "objects": ["SparrowBreast"], "prop": "belly"},
                 {"type": "material", "objects": ["SparrowBib"], "prop": "bib"},
                 {"type": "material", "objects": wing_parts, "prop": "wing"}]
    sp_anims = [{"type": "scale", "prop": "eye-scale"}] + sp_colour + source_anims(
        SRC / "house-sparrow" / "house-sparrow.xml", lambda o, x, y, z: (x * SPARROW_X, y, z))
    df_text = (SRC / "aeshna-juncea" / "aeshna-juncea.ac").read_text()
    df_ac, df_names = convert_ac(df_text)
    files["aeshna-juncea.ac"] = df_ac
    df_anims = source_anims(SRC / "aeshna-juncea" / "aeshna-juncea.xml")
    sw_ac, sw_names = midge_swarm_ac()
    files["midge-swarm.ac"] = sw_ac
    sw_anims = [{"type": "scale", "prop": "scale"}] + [
        {"type": "translate", "object": n, "prop": "g%d-%s" % (i, ax), "axis": vec}
        for i, n in enumerate(sw_names)
        for ax, vec in (("x", (1, 0, 0)), ("y", (0, 1, 0)), ("z", (0, 0, 1)))
    ]
    kinds = [
        ("sparrow", "house-sparrow.ac", sp_names, sp_anims),
        ("dragonfly", "aeshna-juncea.ac", df_names, df_anims),
        ("swarm", "midge-swarm.ac", sw_names, sw_anims),
    ]
    # Deer and coyote: Quaternius' animated animals baked into frames by tools/quaternius_models.py. The glTF
    # sources are not in the repository, so the baked models are kept as they are here.
    nf = 32
    for kind, acname, anims in (
            ("deer", "white-tailed-deer.ac", [
                {"type": "frame", "n": nf, "prefixes": [("doe", "<not><property>@/antlers</property></not>"),
                                                        ("buck", "<property>@/antlers</property>")]},
                {"type": "coat", "n": nf, "prefix": "doe", "role": "coat", "prop": "coat"},
                {"type": "coat", "n": nf, "prefix": "buck", "role": "coat", "prop": "coat"},
                {"type": "coat", "n": nf, "prefix": "buck", "role": "coat2", "prop": "coat2"},
                # December 24: the glowing red nose of one deer in each herd (Nasal/ground.nas sets red-nose)
                {"type": "select-objs", "objects": ["%s_%d_nose" % (p, k) for p in ("doe", "buck") for k in range(nf)],
                 "prop": "red-nose"}]),
            ("coyote", "coyote.ac", [{"type": "frame", "n": nf, "prefixes": [("coy", "")]}])):
        path = OUT / acname
        if path.exists():
            files[acname] = path.read_text()
        prefixes = [p for p, _ in anims[0]["prefixes"]]
        names = ["%s_%d" % (p, k) for p in prefixes for k in range(nf)]
        kinds.append((kind, acname, names, anims))
    # Vultures, made in tools/vulture_models.py.
    for kind, (ac, names, anims) in vulture_models.build_all().items():
        acname = {"tvulture": "turkey-vulture.ac", "bvulture": "black-vulture.ac"}[kind]
        files[acname] = ac
        kinds.append((kind, acname, names, anims))
    # Feral hog, wild turkey, eastern cottontail and the Easter egg, made in tools/eastman_models.py (the pack has none of them).
    for kind, (ac, names, anims) in eastman_models.build_all().items():
        acname = {"hog": "feral-hog.ac", "turkey": "wild-turkey.ac", "rabbit": "eastern-cottontail.ac",
                  "egg": "easter-egg.ac"}[kind]
        files[acname] = ac
        kinds.append((kind, acname, names, anims))
    # Dolphin and whale: Quaternius' Animated Fish Pack (CC0), made by tools/sea_models.py --src DIR. The OBJ
    # sources are not in the repository, so the made models are kept as they are here.
    for kind in ("dolphin", "whale"):
        acname = sea_models.FILES[kind]
        path = OUT / acname
        if path.exists():
            files[acname] = path.read_text()
        kinds.append((kind, acname, sea_models.NAMES[kind], sea_models.ANIMS[kind]))
    # Santa's plane pulled by Rudolph and the team (the user's Christmas Easter egg), made in tools/santa_models.py.
    for kind, (ac, names, anims) in santa_models.build_all().items():
        files["santa-plane.ac"] = ac
        kinds.append((kind, "santa-plane.ac", names, anims))
    # The frog, made in tools/ground_models.py (the pack has none).
    for kind, (ac, names, anims) in ground_models.build_all().items():
        files["southern-leopard-frog.ac"] = ac
        kinds.append((kind, "southern-leopard-frog.ac", names, anims))
    files["CREDITS.md"] = CREDITS
    for kind, ac, names, anims in kinds:
        for i in range(SLOTS[kind]):
            files["slots/%s-%02d.xml" % (kind, i)] = slot_xml(kind, i, "../" + ac, names, anims)
    return files


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("--check", action="store_true")
    a = p.parse_args()
    files = build()
    stale = []
    for rel, text in files.items():
        path = OUT / rel
        if a.check:
            if not path.exists() or path.read_text() != text:
                stale.append(rel)
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
    if a.check:
        extra = [str(p.relative_to(OUT)) for p in OUT.rglob("*") if p.is_file()
                 and str(p.relative_to(OUT)) not in files]
        if stale or extra:
            print("Models/ out of date:", ", ".join(stale + extra)[:400])
            return 1
        print("Models/ up to date (%d files)" % len(files))
        return 0
    print("wrote %d files to %s" % (len(files), OUT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
