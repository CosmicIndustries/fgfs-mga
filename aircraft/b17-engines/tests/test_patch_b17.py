#!/usr/bin/env python3
"""patch_b17.py on a copy of a B-17 folder: install, check, install again (no change), undo back to stock.

  python3 -I test_patch_b17.py B-17_DIR

B-17_DIR may be stock or already patched (a patched copy is undone first, from its recorded backup).
fgfs-mga, GPL-2.0-or-later.
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TOOL = os.path.join(HERE, "..", "patch_b17.py")
sys.path.insert(0, os.path.join(HERE, ".."))
import patch_b17  # noqa: E402


def tree(d):
    out = {}
    for root, _, files in os.walk(d):
        for f in files:
            p = os.path.join(root, f)
            with open(p, "rb") as fh:
                out[os.path.relpath(p, d)] = hashlib.sha256(fh.read()).hexdigest()
    return out


def run(*a):
    r = subprocess.run([sys.executable, "-I", TOOL] + list(a), capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr


def main(src):
    fails = 0

    def ok(what, c, got=""):
        nonlocal fails
        print(("PASS  " if c else "FAIL  ") + what + (" (%s)" % got if got else ""))
        fails += 0 if c else 1

    with tempfile.TemporaryDirectory() as tmp:
        d = os.path.join(tmp, "B-17")
        shutil.copytree(src, d)
        bk = os.path.join(tmp, "backups")
        if os.path.isfile(os.path.join(d, patch_b17.STATE_NAME)):
            rc, out = run("undo", d, "--backups", bk)
            ok("undo a patched copy first", rc == 0, out.strip().splitlines()[-1] if out.strip() else "")
        stock = tree(d)
        stock_fdm = patch_b17.read(os.path.join(d, "Systems/b17-yasim.xml"))
        rc, out = run("check", d)
        ok("check on stock says not in place", rc == 1)
        rc, out = run("install", d, "--backups", bk)
        ok("install", rc == 0, out.strip().splitlines()[-1] if out.strip() else "")
        rc, out = run("check", d)
        ok("check after install", rc == 0, out.strip().splitlines()[-1])
        once = tree(d)
        rc, out = run("install", d, "--backups", bk)
        ok("second install changes nothing", rc == 0 and tree(d) == once)
        fdm = patch_b17.read(os.path.join(d, "Systems/b17-yasim.xml"))
        ok("flight model: four engines read the Nasal's inputs", fdm.count("/fdm/yasim/mga-b17/engine[") >= 4 * 7)
        ok("flight model: turbos and governors", fdm.count('turbo-mul    = "4.2"') == 4 and fdm.count('min-rpm      = "20"') == 4)
        ok("backups outside the aircraft folder", os.path.isdir(bk) and not any("backups" in k for k in tree(d)))
        # an older package's edits (same version) are replaced by this one's, not kept
        fp = os.path.join(d, "Systems/b17-yasim.xml")
        old = patch_b17.read(fp).replace('fine-stop    = "1.0"', 'fine-stop    = "0.25"')
        patch_b17.write(fp, old)
        sp = patch_b17.state_path(d)
        stj = json.load(open(sp)); stj["patched"]["Systems/b17-yasim.xml"] = patch_b17.sha(fp); json.dump(stj, open(sp, "w"))
        rc, out = run("install", d, "--backups", bk)
        ok("a newer package replaces an older one's edits", rc == 0 and patch_b17.read(fp).count('fine-stop    = "1.0"') == 4)
        # the launcher puts a stock file back (an aircraft update): install patches it again
        patch_b17.write(fp, stock_fdm)
        rc, out = run("install", d, "--backups", bk)
        ok("after the launcher puts the stock file back, install patches it again", rc == 0 and "fgfs-mga b17-engines" in patch_b17.read(fp))
        # a file it doesn't know stops the install before anything is written
        d2 = os.path.join(tmp, "B-17b")
        shutil.copytree(src, d2)
        if os.path.isfile(os.path.join(d2, patch_b17.STATE_NAME)):
            run("undo", d2, "--backups", bk)
        with open(os.path.join(d2, "Systems/b17-keyboard.xml"), "w", encoding="iso-8859-1") as fh:
            fh.write("<PropertyList/>\n")
        before = tree(d2)
        rc, out = run("install", d2, "--backups", os.path.join(tmp, "bk2"))
        ok("an unknown file stops the install, nothing written", rc == 2 and tree(d2) == before, out.strip().splitlines()[-1])
        rc, out = run("undo", d, "--backups", bk)
        ok("undo", rc == 0, out.strip().splitlines()[-1])
        same = tree(d) == stock
        ok("undo gives back the stock files exactly", same,
           "" if same else (", ".join(sorted(set(tree(d)) ^ set(stock))) or "contents differ"))
    print("%d failed" % fails)
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
