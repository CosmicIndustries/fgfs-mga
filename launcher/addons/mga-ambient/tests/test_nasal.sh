#!/usr/bin/env bash
# Runs the add-on's pure Nasal (model.nas) with SimGear's own interpreter (fgfs-mga, GPL-2.0-or-later).
#   SIMGEAR_PREFIX=/path/to/simgear/install FG_ROOT=/path/to/fgdata bash launcher/addons/mga-ambient/tests/test_nasal.sh
# Skips (exit 0) without a SimGear install or FlightGear data, saying which.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../../../.." && pwd)"
SG="${SIMGEAR_PREFIX:-}"; FGR="${FG_ROOT:-$HOME/.fgfs/fgdata_2024_1}"
[[ -n "$SG" && -f "$SG/lib/libSimGearCore.a" ]] || { echo "SKIP: set SIMGEAR_PREFIX to a SimGear install"; exit 0; }
[[ -f "$FGR/Nasal/math.nas" && -f "$FGR/Nasal/string.nas" ]] || { echo "SKIP: no FlightGear data at $FGR (set FG_ROOT)"; exit 0; }
tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
c++ -O2 -std=c++17 -I"$SG/include" "$repo/launcher/sky/tests/nasal-run.cxx" "$SG/lib/libSimGearCore.a" -lpthread -o "$tmp/nasal-run"
out="$("$tmp/nasal-run" "math=$FGR/Nasal/math.nas" "string=$repo/launcher/addons/mga-wildlife/tests/prelude.nas" \
  "mgaAmbient_model=$here/../Nasal/model.nas" "$here/test_model.nas")"
echo "$out"
[[ "$out" == *"all passed"* ]]
out2="$("$tmp/nasal-run" "math=$FGR/Nasal/math.nas" "string=$repo/launcher/addons/mga-wildlife/tests/prelude.nas" \
  "stubs=$here/player_stubs.nas" "mgaAmbient_model=$here/../Nasal/model.nas" "mgaAmbient=$here/../Nasal/ambient.nas" \
  "$here/test_player.nas")"
echo "$out2"
[[ "$out2" == *"player: all passed"* ]]
