#!/usr/bin/env bash
# Bench test for the fish passage survey (mga-career fishway.nas; fgfs-mga, GPL-2.0-or-later).
#
#   bash launcher/addons/tests/fishway-bench-test.sh
#
# Checks the route file against the generator (tools/make_fishway.py), then flies the Warrior in the air
# over PHNL on the cloud test bench with the test-only fishway-driver add-on, which moves the survey site
# ahead of the aircraft (the bench has no Georgia scenery), photographs the five spots and checks the
# mission line, the photo lines, the career state and the bypass model (drawn, taken away far off, drawn
# again). Saves a picture of the drawn bypass as Export/bench/fishway-look.png. Never on the board's
# screen: on the ROCK 5B+ fly with fgfs-mga.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADD="$(cd "$HERE/.." && pwd)"
REPO="$(cd "$ADD/../.." && pwd)"
CAR="$ADD/mga-career"
BENCH="${BENCH:-$HOME/fgbench}"
BH="$BENCH/home"
fail=0
ok() { printf 'PASS  %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; fail=1; }
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT

# the route file is the one the generator writes
cp "$CAR/data/fishway.xml" "$work/fishway.xml"
python3 -I "$CAR/tools/make_fishway.py" >/dev/null
if cmp -s "$work/fishway.xml" "$CAR/data/fishway.xml"; then ok "fishway.xml matches make_fishway.py"
else bad "fishway.xml differs from make_fishway.py"; cp "$work/fishway.xml" "$CAR/data/fishway.xml"; fi
xmllint --noout "$CAR/data/fishway.xml" && ok "fishway.xml well-formed" || bad "fishway.xml"

[[ -x "$BH/builds/flightgear-2024.1.7/build/src/Main/fgfs" || -x "$BENCH/flightgear-2024.1.7/build/src/Main/fgfs" ]] ||
  { bad "no bench at $BENCH (tests/bench/setup-fg-bench.sh)"; exit 1; }
log="$BH/.fgfs/fgfs.log"
mkdir -p "$BH/.fgfs/Export/bench"
: > "$log"
HOME="$BH" bash "$REPO/launcher/src/fgfs-mga" warrior balanced --aa 0 --airport PHNL --runway 08L \
  --addons "$CAR $HERE/fishway-driver" -- --disable-sound --disable-real-weather-fetch --geometry=1024x576 \
  --in-air --altitude=1100 --vc=95 --timeofday=noon "--metar=PHNL 241000Z 00000KT 9999 SKC 24/18 A3000" \
  > "$work/fg.txt" 2>&1 &
pid=$!
for _ in $(seq 1 300); do sleep 3; grep -aq "fishway-driver: done" "$log" && break; kill -0 "$pid" 2>/dev/null || break; done
kill "$pid" 2>/dev/null; sleep 3; pkill -f "src/Main/fgfs" 2>/dev/null
last="$(ls -t "$BH/.fgfs/Export/dbgshots/"*.png 2>/dev/null | head -1)"
[[ -n "$last" ]] && cp "$last" "$BH/.fgfs/Export/bench/fishway-look.png"
grep -a "fishway-driver: " "$log" | sed 's/.*fishway-driver: /  driver: /'
grep -aq "fishway-driver: done" "$log" && ok "driver ran every step" || bad "driver did not finish"
grep -aq "fishway-driver: FAIL" "$log" && bad "driver checks (see FAIL lines)" || ok "driver checks"
# the bypass model the add-on wrote: an AC3D file whose vertex and face counts add up
ac="$BH/.fgfs/Export/mga-career/fishway-bypass.ac"
[[ -f "$ac" ]] || ac="$(find "$BH/.fgfs/Export" -name fishway-bypass.ac | head -1)"
if [[ -n "$ac" ]] && python3 -I - "$ac" <<'PY'
import re, sys
t = open(sys.argv[1]).read()
nv = int(re.search(r"numvert (\d+)", t).group(1)); ns = int(re.search(r"numsurf (\d+)", t).group(1))
verts = t.split("numvert")[1].split("numsurf")[0].strip().split("\n")[1:]
assert len(verts) == nv, (len(verts), nv)
refs = [int(l.split()[0]) for l in re.findall(r"^\d+ 0 0$", t, re.M)]
assert t.count("SURF ") == ns and max(refs) < nv, (ns, max(refs))
ys = [float(v.split()[1]) for v in verts]
print("  bypass model: %d vertices, %d faces, height range %.1f to %.1f m" % (nv, ns, min(ys), max(ys)))
PY
then ok "bypass model well-formed"; else bad "bypass model"; fi
exit $fail
