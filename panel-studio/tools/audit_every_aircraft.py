#!/usr/bin/env python3
"""Panel Studio check over every installed aircraft: can each variant's cockpit be opened, and what is it?

    python3 tools/audit_every_aircraft.py [--fg-root DIR] [--json OUT.json] AIRCRAFT_ROOT...

For every aircraft folder under each root and every -set.xml in it, this reports: the 3D cockpit profile
(found, and whether its model graph builds, with part count), the 2D panels found, the cockpit profile
(flight model, engines, display suite) and the display styles that fit it. Read-only. Exit code 1 if any
variant with a 3D model fails to build, so it can gate a board install.
"""
import argparse
import json
import os
import sys
import traceback
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE))
from backend.cockpit_3d import build_cockpit_model_graph, discover_model_profiles  # noqa: E402
from backend.cockpit_profiles import build_profile, load_styles, suggested_styles  # noqa: E402
from backend.panel_importer import discover_panels  # noqa: E402


def audit_folder(folder: Path, fg_root, styles):
    rows = []
    try:
        models = {Path(p["setFile"]).name: p for p in discover_model_profiles(str(folder), fg_root)}
    except Exception as exc:  # a broken package must not stop the whole audit
        models = {}
        print(f"  {folder.name}: 3D profile discovery failed: {exc}", file=sys.stderr)
    try:
        panels = discover_panels(str(folder))
    except Exception:
        panels = []
    for set_file in sorted(folder.glob("*-set.xml"), key=lambda p: p.name.lower()):
        row = {"folder": folder.name, "set": set_file.name, "panels2d": len(panels)}
        try:
            prof = build_profile(set_file, fg_root)
            row.update({k: prof[k] for k in ("id", "name", "flightModel", "engineCount", "role", "displaySuite", "warnings")})
            row["styles"] = suggested_styles(prof, styles)
        except Exception as exc:
            row["profileError"] = f"{type(exc).__name__}: {exc}"
        model = models.get(set_file.name)
        if model is None:
            row["cockpit3d"] = "none"
        else:
            try:
                graph = build_cockpit_model_graph(model, str(folder), fg_root)
                row["cockpit3d"] = "ok"
                row["parts"] = len(graph.get("parts", []))
                row["graphWarnings"] = len(graph.get("warnings", []))
            except Exception as exc:
                row["cockpit3d"] = "error"
                row["cockpitError"] = f"{type(exc).__name__}: {exc}"
                row["trace"] = traceback.format_exc(limit=3)
        rows.append(row)
    return rows


def _json_out_path(name):
    """The report goes only to a .json file inside the folder the tool was started from."""
    base = os.path.realpath(os.getcwd())
    out = os.path.realpath(os.path.join(base, name))
    if not out.startswith(base + os.sep) or not out.endswith(".json"):
        return None
    return out


def _write_json(name, rows):
    out = _json_out_path(name)
    if out is None:
        print(f"not writing {name}: give a .json file inside the current folder", file=sys.stderr)
        return False
    with open(out, "w", encoding="utf-8") as fh:
        fh.write(json.dumps(rows, indent=2))
    return True


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("roots", nargs="+")
    ap.add_argument("--fg-root", default=None)
    ap.add_argument("--json", default=None)
    args = ap.parse_args(argv)
    styles = load_styles()
    rows = []
    for root in args.roots:
        base = Path(root).expanduser()
        if not base.is_dir():
            print(f"skip {root}: not a folder", file=sys.stderr)
            continue
        for folder in sorted((p for p in base.iterdir() if p.is_dir() and not p.name.startswith(".")), key=lambda p: p.name.lower()):
            if any(folder.glob("*-set.xml")):
                rows += audit_folder(folder, args.fg_root, styles)
    fails = [r for r in rows if r.get("cockpit3d") == "error" or "profileError" in r]
    for r in rows:
        print(f"{r['folder'] + '/' + r['set']:<48} 3D {r.get('cockpit3d', '?'):<5} parts {r.get('parts', '-'):>4}  "
              f"{r.get('flightModel', '?'):<5} {r.get('engineCount', '?')}x {r.get('role', '?'):<13} "
              f"{r.get('displaySuite', '?'):<24} styles: {', '.join(r.get('styles', []))}")
        for key in ("cockpitError", "profileError"):
            if key in r:
                print(f"    {key}: {r[key]}")
    with_3d = sum(1 for r in rows if r.get("cockpit3d") != "none")
    ok_3d = sum(1 for r in rows if r.get("cockpit3d") == "ok")
    print(f"\n{len(rows)} variants; 3D cockpit opens for {ok_3d} of {with_3d} that have one; {len(fails)} failures")
    if args.json and not _write_json(args.json, rows):
        return 2
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
