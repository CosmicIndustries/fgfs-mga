#!/usr/bin/env python3
"""List every shader program in FGData's Effects (all techniques/passes), with its files and defines."""
import json, sys, pathlib, xml.etree.ElementTree as ET
root = pathlib.Path(sys.argv[1])
stages = {"vertex-shader": "vert", "fragment-shader": "frag", "geometry-shader": "geom",
          "compute-shader": "comp", "tesscontrol-shader": "tesc", "tessevaluation-shader": "tese"}
progs, seen = [], set()
for eff in sorted((root / "Effects").rglob("*.eff")):
    try:
        tree = ET.parse(eff)
    except ET.ParseError as e:
        print("skip", eff, e, file=sys.stderr); continue
    for pas in tree.iter("pass"):
        prog = pas.find("program")
        if prog is None:
            continue
        files = [(stages[c.tag], (c.text or "").strip()) for c in prog if c.tag in stages and (c.text or "").strip()]
        if not files:
            continue
        defs = sorted({(d.findtext("name") or "").strip() for d in pas.findall("define") if d.findtext("name")})
        key = (tuple(files), tuple(defs))
        if key in seen:
            continue
        seen.add(key)
        progs.append({"effect": str(eff.relative_to(root)), "files": files, "defines": defs})
json.dump(progs, sys.stdout, indent=1)
print(f"{len(progs)} programs", file=sys.stderr)
