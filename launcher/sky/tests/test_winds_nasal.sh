#!/usr/bin/env bash
# Checks the pure parts of mga-winds.nas (dates, file parsing, forecast choice, distance, wind blend, level
# window) against make_winds_reference.py, running the Nasal with SimGear's own interpreter.
#   SIMGEAR_PREFIX=/path/to/simgear/install FG_ROOT=/path/to/fgdata bash launcher/sky/tests/test_winds_nasal.sh
# Skips (exit 0) without a SimGear install or FlightGear data, saying which.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
SG="${SIMGEAR_PREFIX:-}"; FGR="${FG_ROOT:-$HOME/.fgfs/fgdata_2024_1}"
[[ -n "$SG" && -f "$SG/lib/libSimGearCore.a" ]] || { echo "SKIP: set SIMGEAR_PREFIX to a SimGear install"; exit 0; }
[[ -f "$FGR/Nasal/math.nas" ]] || { echo "SKIP: no FlightGear data at $FGR (set FG_ROOT)"; exit 0; }
tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
c++ -O2 -std=c++17 -I"$SG/include" "$here/nasal-run.cxx" "$SG/lib/libSimGearCore.a" -lpthread -o "$tmp/nasal-run"
python3 "$here/make_winds_reference.py" "$tmp/ref"
out="$("$tmp/nasal-run" "math=$FGR/Nasal/math.nas" "mgawinds=$here/../mga-winds.nas" "$here/test_winds.nas" "$tmp/ref")"
echo "$out"
[[ "$out" == *"all passed"* ]]
