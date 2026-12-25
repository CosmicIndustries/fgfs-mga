#!/usr/bin/env bash
# Runs the add-on's pure Nasal (kernel.nas, activity.nas) with SimGear's own interpreter and checks it
# against aircraft/wildlife/ambient.py and impact.py (fgfs-mga, GPL-2.0-or-later).
#   SIMGEAR_PREFIX=/path/to/simgear/install FG_ROOT=/path/to/fgdata bash launcher/addons/mga-wildlife/tests/test_nasal.sh
# Skips (exit 0) without a SimGear install or FlightGear data, saying which.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../../../.." && pwd)"
SG="${SIMGEAR_PREFIX:-}"; FGR="${FG_ROOT:-$HOME/.fgfs/fgdata_2024_1}"
[[ -n "$SG" && -f "$SG/lib/libSimGearCore.a" ]] || { echo "SKIP: set SIMGEAR_PREFIX to a SimGear install"; exit 0; }
[[ -f "$FGR/Nasal/math.nas" ]] || { echo "SKIP: no FlightGear data at $FGR (set FG_ROOT)"; exit 0; }
tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
c++ -O2 -std=c++17 -I"$SG/include" "$repo/launcher/sky/tests/nasal-run.cxx" "$SG/lib/libSimGearCore.a" -lpthread -o "$tmp/nasal-run"
python3 "$here/make_kernel_reference.py" "$tmp/ref.nas"
# the holiday date helpers from ground.nas (they use only math), cut out so the rest needs no property tree
sed -n '/^var DAYS_IN = /,/^var is_easter = /p' "$here/../Nasal/ground.nas" > "$tmp/holidays.nas"
# the songbird mix (BIRDS, pick_bird, bird_for, bird_size) from wildlife.nas, which uses only math
sed -n '/^var SUMMER = /,/^var bird_size = /p' "$here/../Nasal/wildlife.nas" > "$tmp/birds.nas"
out="$("$tmp/nasal-run" "math=$FGR/Nasal/math.nas" "string=$here/prelude.nas" \
  "mgaWildlife_kernel=$here/../Nasal/kernel.nas" "mgaWildlife_activity=$here/../Nasal/activity.nas" \
  "mgaWildlife_holidays=$tmp/holidays.nas" "mgaWildlife_birds=$tmp/birds.nas" "ref=$tmp/ref.nas" "$here/test_kernel.nas")"
echo "$out"
[[ "$out" == *"all passed"* ]]
