#!/usr/bin/env bash
# Checks for aircraft/fleet-detail: built files, the installer (DDS + mipmaps, wrappers, undo) and fgfs-mga's pick.
# Needs python3 with Pillow; ImageMagick for the DDS part (skipped without it).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; REPO="$(cd "$HERE/../.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf -- "$T"' EXIT
pass=0; fail=0
ok()  { echo "ok   $*"; pass=$((pass+1)); }
bad() { echo "FAIL $*"; fail=$((fail+1)); }

# 1. built files: every effect points at a texture that is built, every wrapper includes a model and is listed
python3 -I - "$HERE/built" <<'PY' && ok "effects, wrappers and models.txt agree and are well-formed XML" || bad "built files"
import glob, os, re, sys
import xml.dom.minidom
from PIL import Image
B = sys.argv[1]
for f in glob.glob(os.path.join(B, "*/Models/*.xml")) + glob.glob(os.path.join(B, "*/Models/Detail/*.eff")):
    xml.dom.minidom.parse(f)   # FlightGear refuses a file that is not well-formed (e.g. "--" in a comment)
for plane in ("PA28", "SenecaII", "R22"):
    d = os.path.join(B, plane, "Models")
    for f in os.listdir(os.path.join(d, "Detail")):
        if f.endswith(".eff"):
            x = open(os.path.join(d, "Detail", f)).read()
            for img in re.findall(r"<image>([^<]+)</image>", x):
                if img.startswith("Aircraft/%s/Models/Detail/" % plane):
                    png = os.path.join(d, "Detail", os.path.basename(img)[:-4] + ".png")
                    assert os.path.isfile(png), png
                    im = Image.open(png)
                    assert im.size[0] == im.size[1] and im.size[0] & (im.size[0] - 1) == 0, (png, im.size)
            assert "<dirt-enabled type=\"int\">1</dirt-enabled>" in x, f
    for line in open(os.path.join(d, "Detail", "models.txt")):
        if line.startswith("#") or not line.strip(): continue
        ident, path = line.split()
        w = os.path.join(d, os.path.basename(path))
        assert os.path.isfile(w), w
        assert re.search(r'<PropertyList include="[^"]+\.xml">', open(w).read()), w
PY

# 2. installer into a fake aircraft folder
AC="$T/Aircraft"; mkdir -p "$AC/PA28/Models" "$AC/SenecaII/Models"
echo '<PropertyList/>' > "$AC/PA28/Models/PA28-161-160.xml"     # only the Warrior's model is there
echo '<PropertyList/>' > "$AC/SenecaII/Models/SenecaII.xml"
echo '<PropertyList/>' > "$AC/SenecaII/Models/PA44-180.xml"
echo 'mine' > "$AC/PA28/Models/PA28-161-160-detail.xml"         # an older copy, to be backed up
out="$(HOME="$T" bash "$HERE/install-fleet-detail.sh" "$AC" 2>&1)"; rc=$?
[[ $rc -eq 0 ]] && ok "installer runs" || bad "installer rc $rc: $out"
[[ "$out" == *"skip R22: not installed"* ]] && ok "missing aircraft skipped" || bad "R22 not skipped"
[[ -f "$AC/PA28/Models/PA28-161-160-detail.xml" && ! -e "$AC/PA28/Models/PA28-181-MGA-detail.xml" ]] \
  && ok "wrapper only where its model exists" || bad "wrappers"
[[ "$(grep -vc '^#' "$AC/PA28/Models/Detail/models.txt")" == 1 ]] && ok "models.txt lists only installed models" || bad "models.txt"
[[ "$(grep -vc '^#' "$AC/SenecaII/Models/Detail/models.txt")" == 2 ]] && ok "Seneca: SenecaII and PA44-180 listed" || bad "seneca models.txt"
ls "$T"/.fgfs/livery-backups/fleet-detail-*/PA28/Models/PA28-161-160-detail.xml >/dev/null 2>&1 \
  && ok "older file backed up" || bad "no backup"
if command -v convert >/dev/null 2>&1; then
  python3 -I - "$AC" <<'PY' && ok "DDS: DXT, full mip chain, flipped" || bad "DDS"
import os, struct, sys
from PIL import Image
AC = sys.argv[1]
for plane in ("PA28", "SenecaII"):
    d = os.path.join(AC, plane, "Models", "Detail")
    for f in os.listdir(d):
        if not f.endswith(".dds"): continue
        h = open(os.path.join(d, f), "rb").read(128)
        assert h[:4] == b"DDS ", f
        height, width, = struct.unpack("<II", h[12:20]); mips = struct.unpack("<I", h[28:32])[0]
        fourcc = h[84:88]
        assert fourcc in (b"DXT1", b"DXT5"), (f, fourcc)
        assert mips >= 10, (f, mips)          # 2048 -> 12 levels
        png = Image.open(os.path.join(d, f[:-4] + ".png")).convert("RGB")
        dds = Image.open(os.path.join(d, f)).convert("RGB")
        a = png.resize((64, 64)); b = dds.transpose(Image.FLIP_TOP_BOTTOM).resize((64, 64))
        diff = sum(abs(x - y) for p, q in zip(zip(*[iter(a.tobytes())]*3), zip(*[iter(b.tobytes())]*3)) for x, y in zip(p, q)) / (64 * 64 * 3)
        assert diff < 12, (f, diff)            # same picture once flipped back
    eff = open(os.path.join(d, [x for x in os.listdir(d) if x.endswith(".eff")][0])).read()
    assert ".dds</image>" in eff
PY
else echo "skip DDS checks: no ImageMagick"; fi
# 2b. an Update with nothing new converts and backs up nothing; a changed image is converted alone
nbk="$(ls "$T/.fgfs/livery-backups" 2>/dev/null | wc -l)"
dds="$(find "$AC/PA28/Models/Detail" -name '*.dds' | head -1)"; t0="$(stat -c %Y "$dds")"; sleep 1
out="$(HOME="$T" bash "$HERE/install-fleet-detail.sh" "$AC" 2>&1)"
[[ "$(stat -c %Y "$dds")" == "$t0" && "$(ls "$T/.fgfs/livery-backups" 2>/dev/null | wc -l)" == "$nbk" ]] \
  && ok "second install converts and backs up nothing" || bad "second install redid work: $out"
[[ "$out" == *" 0 written"* ]] && ok "says nothing was written" || bad "summary: $(echo "$out" | tail -1)"
out="$(HOME="$T" bash "$HERE/install-fleet-detail.sh" --png "$AC" 2>&1)"
grep -q '\.png</image>' "$AC/PA28/Models/Detail/fuselage-detail.eff" && ok "--png points the effects at the PNGs" || bad "--png"

# 3. fgfs-mga picks the -detail model, --no-detail and an explicit model path do not
FG="$REPO/launcher/src/fgfs-mga"
mkdir -p "$T/.config/fgfs-mga" "$AC/PA28"; touch "$AC/PA28/PA28-161-160-set.xml"
printf 'AIRCRAFT_DIRS="%s"\nFG_HOME_DIR="%s/.fgfs"\n' "$AC" "$T" > "$T/.config/fgfs-mga/config"
o1="$(HOME="$T" bash "$FG" warrior fast -n 2>&1)"; o2="$(HOME="$T" bash "$FG" warrior fast --no-detail -n 2>&1)"
o3="$(HOME="$T" bash "$FG" warrior fast -n -- --prop:/sim/model/path=Aircraft/PA28/Models/PA28-161-160.xml 2>&1)"
[[ "$o1" == *"/sim/model/path=Aircraft/PA28/Models/PA28-161-160-detail.xml"* ]] && ok "fgfs-mga flies the detail model" || bad "no detail model: $o1"
[[ "$o2" != *"-detail.xml"* ]] && ok "--no-detail flies the plain model" || bad "--no-detail"
[[ "$(grep -o 'sim/model/path=' <<<"$o3" | wc -l)" == 1 ]] && ok "a model path you give wins" || bad "explicit model path"

# 4. undo
HOME="$T" bash "$HERE/install-fleet-detail.sh" --undo "$AC" >/dev/null 2>&1   # undoes the --png install
HOME="$T" bash "$HERE/install-fleet-detail.sh" --undo "$AC" >/dev/null 2>&1   # undoes the first install
[[ "$(cat "$AC/PA28/Models/PA28-161-160-detail.xml" 2>/dev/null)" == mine && ! -e "$AC/SenecaII/Models/Detail" ]] \
  && ok "undo puts back the older file and removes the rest" || { bad "undo"; cat "$AC/PA28/Models/PA28-161-160-detail.xml" | head -2; find "$AC" -path "*Detail*"; ls "$T/.fgfs/livery-backups"; }
echo "$pass passed, $fail failed"; [[ $fail -eq 0 ]]
