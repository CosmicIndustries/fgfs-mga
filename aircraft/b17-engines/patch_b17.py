#!/usr/bin/env python3
"""B-17G engines, turbos, propellers and engine controls for FGAddon's B-17 (fgfs-mga, GPL-2.0-or-later).

  patch_b17.py install  [B-17 dir] [--backups DIR]    add or refresh everything below
  patch_b17.py undo     [B-17 dir] [--backups DIR]    put back the files the install changed
  patch_b17.py check    [B-17 dir]                    say what is in place, change nothing
  patch_b17.py find                                   print the B-17 folder it would use

B-17 dir defaults to the FGAddon B-17 under ~/.fgfs/Aircraft (the launcher's Aircraft page installs it in a
catalog folder such as ~/.fgfs/Aircraft/org.flightgear.fgaddon.stable_2024/Aircraft/B-17; a plain
~/.fgfs/Aircraft/B-17 works too). Backups go to ~/cosmic-fleet/backups (outside the aircraft folders, so
FlightGear never loads a backup copy as an aircraft). Every source check runs before the first write; a file
this script doesn't recognise is left alone and named. Running install twice changes nothing.

If the launcher updates the B-17 later, it puts the stock files back: run install again (the Board window's
Update does).

What it changes:
  Systems/b17-yasim.xml        R-1820-97 engines with GE turbos, 11 ft 7 in governed feathering props (16:9
                               reduction), engine inputs from the Nasal below, crew and bomb weights, cruise
                               solve at 287 mph at 25,000 ft (tools/make_fdm.py writes it from the stock file)
  Systems/b17-base.xml         loads Nasal/mga-b17-engines.nas
  Systems/b17-keyboard.xml     } : the copilot runs the real start (or shutdown), not the instant autostart
  Dialogs/b17-menu.xml         Boeing B17 > Engines window; the AutoStart/AutoStop item becomes the copilot's start
  Models/Interior/Panel/Pedestal/pedestal.xml   the engine controls model on the pedestal
  b17-set.xml                  tags: variable-pitch and turbocharged, not fixed-pitch
What it adds: Nasal/mga-b17-engines.nas, Dialogs/mga-b17-engines.xml, Models/mga-engine-controls/.
"""
import glob
import hashlib
import json
import os
import re
import shutil
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
FILES = os.path.join(HERE, "files")
sys.path.insert(0, os.path.join(HERE, "tools"))
import make_fdm  # noqa: E402

MARK = "fgfs-mga b17-engines"
STATE_NAME = "b17-engines-state.json"
VERSION = "1.0.0"   # bump when an edit below changes: install then undoes the old one first
ENC = "iso-8859-1"

EDITED = ["Systems/b17-yasim.xml", "Systems/b17-base.xml", "Systems/b17-keyboard.xml", "Dialogs/b17-menu.xml",
          "Models/Interior/Panel/Pedestal/pedestal.xml", "b17-set.xml"]
ADDED = ["Nasal/mga-b17-engines.nas", "Dialogs/mga-b17-engines.xml", "Models/mga-engine-controls"]


def read(p):
    with open(p, encoding=ENC) as fh:
        return fh.read()


def write(p, t):
    with open(p, "w", encoding=ENC) as fh:
        fh.write(t)


# ---------------------------------------------------------------- the edits (text in, text out)
def patch_fdm(t):
    if MARK in t:
        return t
    if t.count("<propeller ") != 4 or "<!-- Engine left exterior-->" not in t or "<!-- Left wheel -->" not in t:
        raise ValueError("Systems/b17-yasim.xml: not the four-propeller FGAddon file this was written for")
    return make_fdm.transform(t)


def patch_base(t):
    if MARK in t:
        return t
    if t.count("    <engines>\n      <file>Aircraft/B-17/Nasal/engines-yasim.nas</file>\n    </engines>") != 1:
        raise ValueError("Systems/b17-base.xml: no single engines Nasal block")
    return t.replace("    <engines>\n      <file>Aircraft/B-17/Nasal/engines-yasim.nas</file>\n    </engines>",
                     "    <engines>\n      <file>Aircraft/B-17/Nasal/engines-yasim.nas</file>\n    </engines>\n"
                     "    <mgaB17> <!-- %s -->\n      <file>Aircraft/B-17/Nasal/mga-b17-engines.nas</file>\n"
                     "    </mgaB17>" % MARK, 1)


def patch_keyboard(t):
    if MARK in t:
        return t
    m = re.search(r"    <key n=\"125\">.*?</key>\n", t, flags=re.S)
    if not m or "AutoStart/AutoStop" not in m.group(0):
        raise ValueError("Systems/b17-keyboard.xml: no } AutoStart key")
    new = ("    <key n=\"125\"> <!-- %s: the copilot runs the real start or shutdown -->\n      <name>}</name>\n"
           "      <desc>Copilot: start or stop the engines (the checklist's sequence)</desc>\n"
           "      <binding>\n        <command>nasal</command>\n        <script>mgaB17.copilot();</script>\n"
           "      </binding>\n    </key>\n" % MARK)
    return t[:m.start()] + new + t[m.end():]


def patch_menu(t):
    if MARK in t:
        return t
    m = re.search(r"      <item>\n        <label>AutoStart/AutoStop</label>.*?\n      </item>\n", t, flags=re.S)
    if not m:
        raise ValueError("Dialogs/b17-menu.xml: no AutoStart/AutoStop item")
    new = ("      <item> <!-- %s -->\n        <label>Engines (start, turbos, propellers)</label>\n"
           "        <binding>\n          <command>nasal</command>\n          <script>mgaB17.dialog.open();</script>\n"
           "        </binding>\n      </item>\n"
           "      <item> <!-- %s -->\n        <label>Copilot: start or stop the engines</label>\n"
           "        <binding>\n          <command>nasal</command>\n          <script>mgaB17.copilot();</script>\n"
           "        </binding>\n      </item>\n" % (MARK, MARK))
    return t[:m.start()] + new + t[m.end():]


def patch_pedestal(t):
    if MARK in t:
        return t
    if t.count("</PropertyList>") != 1:
        raise ValueError("pedestal.xml: no single </PropertyList>")
    add = ("  <!-- %s: throttles, propeller and mixture levers, turbo dial, feathering buttons -->\n"
           "  <model>\n    <path>Aircraft/B-17/Models/mga-engine-controls/engine-controls.xml</path>\n"
           "  </model>\n\n</PropertyList>" % MARK)
    return t.replace("</PropertyList>", add, 1)


def patch_set(t):
    if MARK in t:
        return t
    if t.count("<tag>fixed-pitch</tag>") != 1:
        raise ValueError("b17-set.xml: no fixed-pitch tag")
    return t.replace("<tag>fixed-pitch</tag>",
                     "<tag>variable-pitch</tag> <!-- %s -->\n      <tag>turbocharged</tag>" % MARK, 1)


EDITS = {"Systems/b17-yasim.xml": patch_fdm, "Systems/b17-base.xml": patch_base,
         "Systems/b17-keyboard.xml": patch_keyboard, "Dialogs/b17-menu.xml": patch_menu,
         "Models/Interior/Panel/Pedestal/pedestal.xml": patch_pedestal, "b17-set.xml": patch_set}


# ---------------------------------------------------------------- finding the B-17
def find_b17():
    base = os.path.expanduser("~/.fgfs/Aircraft")
    hits = []
    for pat in ("B-17/b17-set.xml", "*/Aircraft/B-17/b17-set.xml"):
        hits += glob.glob(os.path.join(base, pat))
    hits = [os.path.dirname(h) for h in hits if "backups" not in h and ".bak" not in h]
    return sorted(set(hits))


def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as fh:
        h.update(fh.read())
    return h.hexdigest()


def state_path(d):
    return os.path.join(d, STATE_NAME)


def load_state(d):
    try:
        with open(state_path(d)) as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return None


# ---------------------------------------------------------------- commands
def check(d):
    st = load_state(d)
    ok = True
    for rel in EDITED:
        p = os.path.join(d, rel)
        there = os.path.isfile(p) and MARK in read(p)
        ok &= there
        print("%-46s %s" % (rel, "patched" if there else "stock (not patched)"))
    for rel in ADDED:
        there = os.path.exists(os.path.join(d, rel))
        ok &= there
        print("%-46s %s" % (rel, "in place" if there else "missing"))
    print("version: %s" % (st["version"] if st else "none"))
    if st and st.get("version") != VERSION:
        ok = False
        print("installed %s, this is %s: install refreshes it" % (st.get("version"), VERSION))
    # added files match this version
    for rel in ADDED:
        src, dst = os.path.join(FILES, rel), os.path.join(d, rel)
        if os.path.isfile(src) and os.path.isfile(dst) and sha(src) != sha(dst):
            ok = False
            print("%s differs from this version" % rel)
    print("B-17 engines: %s" % ("in place" if ok else "not (fully) in place"))
    return 0 if ok else 1


def install(d, backups):
    st = load_state(d)
    if st and st.get("version") != VERSION:
        print("undoing version %s first" % st.get("version"))
        r = undo(d, backups)
        if r:
            return r
        st = None
    # every check before the first write
    new = {}
    fresh = []   # files the launcher put back to a (new) stock copy since the install
    for rel in EDITED:
        p = os.path.join(d, rel)
        if not os.path.isfile(p):
            print("ERROR: %s is missing; nothing changed" % p)
            return 2
        # Build from the stock copy, not from the patched file, so a newer package (same version or not)
        # replaces the old edits instead of finding its marker and leaving them.
        base = p
        if st is not None and sha(p) == st.get("patched", {}).get(rel):
            base = os.path.join(st["backup"], rel)
            if not os.path.isfile(base):
                print("ERROR: backup missing: %s; nothing changed" % base)
                return 2
        elif st is not None:
            fresh.append(rel)
        try:
            new[rel] = EDITS[rel](read(base))
        except ValueError as e:
            print("ERROR: %s; nothing changed" % e)
            return 2
    for rel in ADDED:
        if not os.path.exists(os.path.join(FILES, rel)):
            print("ERROR: package file missing: %s" % rel)
            return 2
    changed = [rel for rel in EDITED if new[rel] != read(os.path.join(d, rel))]
    if st is None:
        stamp = time.strftime("%Y%m%d-%H%M%S")
        bk = os.path.join(backups, "b17-engines-" + stamp)
        os.makedirs(bk, exist_ok=True)
        for rel in EDITED:
            os.makedirs(os.path.dirname(os.path.join(bk, rel)), exist_ok=True)
            shutil.copy2(os.path.join(d, rel), os.path.join(bk, rel))
        st = {"version": VERSION, "backup": bk, "stock": {rel: sha(os.path.join(bk, rel)) for rel in EDITED},
              "time": stamp}
    for rel in fresh:   # keep the launcher's new stock file as the one undo puts back
        shutil.copy2(os.path.join(d, rel), os.path.join(st["backup"], rel))
        st["stock"][rel] = sha(os.path.join(st["backup"], rel))
    for rel in changed:
        write(os.path.join(d, rel), new[rel])
    for rel in ADDED:
        src, dst = os.path.join(FILES, rel), os.path.join(d, rel)
        if os.path.isdir(src):
            if os.path.isdir(dst):
                shutil.rmtree(dst)
            shutil.copytree(src, dst)
        else:
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copy2(src, dst)
    st["patched"] = {rel: sha(os.path.join(d, rel)) for rel in EDITED}
    with open(state_path(d), "w") as fh:
        json.dump(st, fh, indent=1)
    print("B-17 engines %s installed in %s (%d files edited, backup %s)" % (VERSION, d, len(changed), st["backup"]))
    return 0


def undo(d, backups):
    st = load_state(d)
    if not st:
        print("nothing to undo in %s (no %s)" % (d, STATE_NAME))
        return 1
    bk = st["backup"]
    for rel in EDITED:
        if not os.path.isfile(os.path.join(bk, rel)):
            print("ERROR: backup missing: %s; nothing changed" % os.path.join(bk, rel))
            return 2
    for rel in EDITED:
        p = os.path.join(d, rel)
        if os.path.isfile(p) and sha(p) not in (st.get("patched", {}).get(rel), st["stock"].get(rel)):
            print("NOTE: %s changed since the install (the launcher may have updated the B-17); put back anyway" % rel)
        shutil.copy2(os.path.join(bk, rel), p)
    for rel in ADDED:
        p = os.path.join(d, rel)
        if os.path.isdir(p):
            shutil.rmtree(p)
        elif os.path.isfile(p):
            os.remove(p)
    os.remove(state_path(d))
    print("B-17 engines removed from %s (stock files from %s)" % (d, bk))
    return 0


def main(argv):
    if not argv or argv[0] not in ("install", "undo", "check", "find"):
        print(__doc__)
        return 64
    cmd, rest = argv[0], argv[1:]
    backups = os.path.expanduser("~/cosmic-fleet/backups")
    if "--backups" in rest:
        i = rest.index("--backups")
        backups = rest[i + 1]
        rest = rest[:i] + rest[i + 2:]
    if cmd == "find":
        hits = find_b17()
        print("\n".join(hits) if hits else "no FGAddon B-17 under ~/.fgfs/Aircraft")
        return 0 if hits else 1
    if rest:
        d = os.path.abspath(os.path.expanduser(rest[0]))
    else:
        hits = find_b17()
        if not hits:
            print("no FGAddon B-17 under ~/.fgfs/Aircraft: install it from the launcher's Aircraft page first")
            return 3
        if len(hits) > 1:
            print("more than one B-17; give the folder:\n  " + "\n  ".join(hits))
            return 3
        d = hits[0]
    if not os.path.isfile(os.path.join(d, "b17-set.xml")):
        print("%s has no b17-set.xml" % d)
        return 3
    return {"install": install, "undo": undo}.get(cmd, lambda d, b: check(d))(d, backups)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
