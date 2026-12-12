#!/usr/bin/env python3
"""Add the Aquila flight suit to FlightGear's shared walker files.

usage: patch_fgdata.py STAGE_DIR FGROOT BACKUP_DIR [--undo]

Only files created by this installer are removed on undo. Existing destination
assets are refused unless a prior installer manifest proves ownership.
"""
import json
import os
import shutil
import sys
import tempfile

MARK = "<!-- aquila-walker outfit5 -->"
MARK_H = "<!-- aquila-walker headgear4 -->"
MANIFEST = "aquila-walker-fgdata-manifest.json"
OURS = [
    "outfit/aquila-flightsuit-m.xml",
    "outfit/aquila-flightsuit-f.xml",
    "outfit/aquila-flightsuit-m.png",
    "outfit/aquila-flightsuit-f.png",
    "outfit/aquila-flightsuit-m.ac",
    "outfit/aquila-flightsuit-f.ac",
    "Themes/Waldo_aquila.xml",
    "Themes/Amelia_aquila.xml",
    "Themes/Waldo_aquila_jet.xml",
    "Themes/Amelia_aquila_jet.xml",
    "equipment/aquila-helmet.ac",
    "equipment/aquila-helmet.png",
    "equipment/aquila-helmet.xml",
]


def read(path, encoding="utf-8"):
    with open(path, encoding=encoding) as fh:
        return fh.read()


def write(path, text, encoding="utf-8"):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding=encoding) as fh:
        fh.write(text)


def save_manifest(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".aquila-manifest-", dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(data, fh, indent=2, sort_keys=True)
            fh.write("\n")
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)


def main():
    if len(sys.argv) < 4:
        raise SystemExit("usage: patch_fgdata.py STAGE_DIR FGROOT BACKUP_DIR [--undo]")
    stage, fgroot, backup = sys.argv[1:4]
    undo = "--undo" in sys.argv
    home = os.path.join(fgroot, "Aircraft/Generic/Human")
    models = os.path.join(home, "Models")
    inc = os.path.join(models, "walker-inc.xml")
    wlk = os.path.join(models, "walker.xml")
    nas = os.path.join(home, "Nasal/walk.nas")
    stage_models = os.path.join(stage, "Aircraft/Generic/Human/Models")
    manifest_path = os.path.join(backup, MANIFEST)
    backup_models = os.path.join(backup, "fgdata/Aircraft/Generic/Human/Models")
    backup_nas = os.path.join(backup, "fgdata/Aircraft/Generic/Human/Nasal/walk.nas")

    if undo:
        if not os.path.isfile(manifest_path):
            print("no Aquila FGData install manifest; nothing removed")
            return
        with open(manifest_path, encoding="utf-8") as fh:
            state = json.load(fh)
        targets = state.get("created_files", [])
        backups = state.get("backups", [])
        # Validate all recovery sources before deleting or restoring anything.
        backup_map = {
            "walker-inc.xml": os.path.join(backup_models, "walker-inc.xml"),
            "walker.xml": os.path.join(backup_models, "walker.xml"),
            "Nasal/walk.nas": backup_nas,
        }
        missing = [key for key in backups if not os.path.isfile(backup_map[key])]
        if missing:
            raise SystemExit("ERROR: missing recovery backup(s); no files changed: " + ", ".join(missing))
        for key in backups:
            target = nas if key == "Nasal/walk.nas" else os.path.join(models, key)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            shutil.copy2(backup_map[key], target)
            print("restored", key)
        for rel in targets:
            target = os.path.join(models, rel)
            if os.path.isfile(target):
                os.remove(target)
                print("removed", rel)
        os.remove(manifest_path)
        print("Aquila FGData patch undone")
        return

    # Preflight: verify all dependencies and anchors before creating backups or
    # touching fgdata. This also prevents a partial copy from looking installed.
    for path in (inc, wlk, nas,
                 os.path.join(models, "outfit/flightsuit-m.ac"),
                 os.path.join(models, "outfit/flightsuit-f.ac")):
        if not os.path.isfile(path):
            raise SystemExit("ERROR: required FlightGear file missing: " + path)
    for rel in OURS:
        if rel.endswith(".ac") and rel.startswith("outfit/"):
            continue
        source = os.path.join(stage_models, rel)
        if not os.path.isfile(source):
            raise SystemExit("ERROR: staged Aquila asset missing: " + source)

    manifest = None
    if os.path.isfile(manifest_path):
        with open(manifest_path, encoding="utf-8") as fh:
            manifest = json.load(fh)
        if manifest.get("created_files") != OURS:
            raise SystemExit("ERROR: install manifest does not match this asset set; refusing update")
    else:
        inc_text, wlk_text = read(inc), read(wlk)
        if MARK in inc_text or MARK_H in inc_text or MARK in wlk_text:
            raise SystemExit("ERROR: Aquila markers exist without an install manifest; refusing to guess file ownership")
        collisions = [rel for rel in OURS if os.path.lexists(os.path.join(models, rel))]
        if collisions:
            raise SystemExit("ERROR: destination asset(s) already exist; refusing to overwrite: " + ", ".join(collisions))
        if "<outfit4>Aircraft/Generic/Human/Models/outfit/coat-m.xml</outfit4>" not in inc_text:
            raise SystemExit("ERROR: walker-inc.xml outfit4 anchor not found")
        if "<!-- Outfits -->" not in inc_text:
            raise SystemExit("ERROR: walker-inc.xml Outfits anchor not found")
        if "  <object-name>headgear3</object-name>\n </animation>" not in inc_text:
            raise SystemExit("ERROR: walker-inc.xml headgear anchor not found")
        if "<!-- Eyewear -->" not in inc_text:
            raise SystemExit("ERROR: walker-inc.xml Eyewear anchor not found")
        if "<outfit3>Aircraft/Generic/Human/Models/outfit/airliner-f.xml</outfit3>" not in wlk_text:
            raise SystemExit("ERROR: walker.xml female outfit anchor not found")

        nas_text = read(nas)
        backups = ["walker-inc.xml", "walker.xml"]
        if 'var c_airspeed_mps = getprop("velocities/airspeed-kt") * 0.51444444;' in nas_text:
            backups.append("Nasal/walk.nas")
        # Create recovery snapshots before publishing the manifest.
        os.makedirs(backup_models, exist_ok=True)
        shutil.copy2(inc, os.path.join(backup_models, "walker-inc.xml"))
        shutil.copy2(wlk, os.path.join(backup_models, "walker.xml"))
        if "Nasal/walk.nas" in backups:
            os.makedirs(os.path.dirname(backup_nas), exist_ok=True)
            shutil.copy2(nas, backup_nas)
        manifest = {"schema": 1, "created_files": OURS, "backups": backups}
        save_manifest(manifest_path, manifest)

    # If a prior manifest exists, verify its recovery material before modifying.
    backup_map = {
        "walker-inc.xml": os.path.join(backup_models, "walker-inc.xml"),
        "walker.xml": os.path.join(backup_models, "walker.xml"),
        "Nasal/walk.nas": backup_nas,
    }
    missing = [key for key in manifest.get("backups", []) if not os.path.isfile(backup_map[key])]
    if missing:
        raise SystemExit("ERROR: missing recovery backup(s); no files changed: " + ", ".join(missing))

    # Copy new assets. The manifest has already recorded exactly what this
    # operation owns, so an interrupted install can be safely undone.
    for rel in OURS:
        if rel.startswith("outfit/") and rel.endswith(".ac"):
            continue
        src = os.path.join(stage_models, rel)
        dst = os.path.join(models, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(src, dst)

    for gender in ("m", "f"):
        source = os.path.join(models, f"outfit/flightsuit-{gender}.ac")
        target = os.path.join(models, f"outfit/aquila-flightsuit-{gender}.ac")
        mesh = read(source, encoding="latin-1")
        count = mesh.count('texture "flightsuit.png"')
        mesh = mesh.replace('texture "flightsuit.png"', f'texture "aquila-flightsuit-{gender}.png"')
        write(target, mesh, encoding="latin-1")
        print(f"aquila-flightsuit-{gender}.ac: {count} textures pointed at aquila-flightsuit-{gender}.png")

    inc_text, wlk_text = read(inc), read(wlk)
    if MARK not in inc_text:
        anchor = "<outfit4>Aircraft/Generic/Human/Models/outfit/coat-m.xml</outfit4>"
        inc_text = inc_text.replace(anchor, anchor + "\n\t\t" + MARK +
                                    "\n\t\t<outfit5>Aircraft/Generic/Human/Models/outfit/aquila-flightsuit-m.xml</outfit5>", 1)
        anchor = "<!-- Outfits -->"
        block = ("<!-- Outfits -->\n\n\t" + MARK + "\n\t<model>\n  <path alias=\"../../models/outfit5\"/>\n"
                 "\t\t<name>outfit5</name>\n\t</model>\n <animation>\n  <type>select</type>\n"
                 "  <object-name>outfit5</object-name>\n  <condition>\n   <equals>\n"
                 "\t\t<property alias=\"../../../../appearence-props/outfit\"/>\n    <value>5</value>\n"
                 "   </equals>\n  </condition>\n </animation>\n")
        inc_text = inc_text.replace(anchor, block, 1)

    if MARK_H not in inc_text:
        anchor = "  <object-name>headgear3</object-name>\n </animation>"
        inc_text = inc_text.replace(anchor, "  <object-name>headgear3</object-name>\n  <object-name>headgear4</object-name>\n </animation>", 1)
        anchor = "<!-- Eyewear -->"
        block = ("\t" + MARK_H + "\n\t<model>\n\t\t<path>Aircraft/Generic/Human/Models/equipment/aquila-helmet.xml</path>\n"
                 "\t\t<name>headgear4</name>\n\t</model>\n <animation>\n  <type>select</type>\n  <object-name>headgear4</object-name>\n"
                 "  <condition>\n   <equals>\n\t\t<property alias=\"../../../../appearence-props/headgear\"/>\n    <value>4</value>\n"
                 "   </equals>\n  </condition>\n </animation>\n\n")
        inc_text = inc_text.replace(anchor, block + anchor, 1)

    if MARK not in wlk_text:
        anchor = "<outfit3>Aircraft/Generic/Human/Models/outfit/airliner-f.xml</outfit3>"
        wlk_text = wlk_text.replace(anchor, anchor + "\n\t\t" + MARK +
                                    "\n\t\t<outfit5>Aircraft/Generic/Human/Models/outfit/aquila-flightsuit-f.xml</outfit5>", 1)

    write(inc, inc_text)
    write(wlk, wlk_text)
    nas_text = read(nas)
    old = 'var c_airspeed_mps = getprop("velocities/airspeed-kt") * 0.51444444;'
    new = 'var c_airspeed_mps = getprop("velocities/groundspeed-kt") * 0.51444444;  # aquila-walker: momentum over the ground'
    if old in nas_text:
        write(nas, nas_text.replace(old, new, 1))
    print("Aquila FGData patch installed")
    

if __name__ == "__main__":
    main()
