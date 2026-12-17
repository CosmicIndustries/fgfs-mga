#!/usr/bin/env bash
# Checks mga-satellites.nas (SGP4 in Nasal, sidereal time, sky limit) against the reference `sgp4` package,
# running the Nasal with SimGear's own interpreter outside FlightGear.
#   SIMGEAR_PREFIX=/path/to/simgear/install FG_ROOT=/path/to/fgdata bash launcher/sky/tests/test_sgp4_nasal.sh
# Needs: a SimGear install (include/ + lib/libSimGearCore.a), FlightGear data (Nasal/math.nas), python3 with
# `sgp4` (test machine only). Skips (exit 0) when any is missing, saying which.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
SG="${SIMGEAR_PREFIX:-}"; FGR="${FG_ROOT:-$HOME/.fgfs/fgdata_2024_1}"
[[ -n "$SG" && -f "$SG/lib/libSimGearCore.a" ]] || { echo "SKIP: set SIMGEAR_PREFIX to a SimGear install"; exit 0; }
[[ -f "$FGR/Nasal/math.nas" ]] || { echo "SKIP: no FlightGear data at $FGR (set FG_ROOT)"; exit 0; }
python3 -c "import sgp4" 2>/dev/null || { echo "SKIP: python3 has no sgp4 package (pip install sgp4)"; exit 0; }
tmp="$(mktemp -d)"; trap 'rm -rf -- "$tmp"' EXIT
c++ -O2 -std=c++17 -I"$SG/include" "$here/nasal-run.cxx" "$SG/lib/libSimGearCore.a" -lpthread -o "$tmp/nasal-run"
python3 "$here/make_sgp4_reference.py" "$tmp/ref"
"$tmp/nasal-run" "math=$FGR/Nasal/math.nas" "mgasats=$here/../mga-satellites.nas" "$here/test_sgp4.nas" "$tmp/ref"
