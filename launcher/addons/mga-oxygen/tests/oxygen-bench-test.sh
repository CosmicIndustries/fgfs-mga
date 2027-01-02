#!/usr/bin/env bash
# mga-oxygen tests (fgfs-mga, GPL-2.0-or-later).
#   bash oxygen-bench-test.sh unit    core.nas against the 1944 manual (nasal-run; SimGear from the bench or the system)
#   bash oxygen-bench-test.sh bench   FlightGear's B-17 at 25,000 ft on the cloud bench, through the fgfs-mga launcher:
#                                     masks, blinkers, an oxygen check, a frozen mask, a crewman sent back,
#                                     the pilot passing out and the copilot reviving him. Sim time at 10x,
#                                     fixed position (--fdm=null: the oxygen system reads only the air around it).
#   bash oxygen-bench-test.sh fly     the same add-on on the real YASim B-17 in the air for 2 sim minutes, to
#                                     prove it loads beside the aircraft's own systems (no errors, blinkers move)
# Needs a bench from tests/bench/setup-fg-bench.sh with FGAddon B-17 in BENCH/home/.fgfs/Aircraft/B-17.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../../../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"; BH="$BENCH/home"
ADDONS="$REPO/launcher/addons"
fail=0; ok() { printf 'PASS  %s\n' "$*"; }; bad() { printf 'FAIL  %s\n' "$*"; fail=1; }
work="$(mktemp -d)"; trap 'rm -rf -- "$work"' EXIT

unit() {
  local inc=() libs=(-lSimGearCore)
  [[ -f "$BENCH/prefix-openal/lib/libSimGearCore.a" ]] && { inc=(-I"$BENCH/prefix-openal/include"); libs=("$BENCH/prefix-openal/lib/libSimGearCore.a"); }
  gcc "${inc[@]}" -c "$ADDONS/tests/nasal-run.c" -o "$work/nr.o" && g++ "$work/nr.o" -o "$work/nasal-run" "${libs[@]}" -lz -lpthread \
    || { bad "build nasal-run"; return; }
  "$work/nasal-run" --check "$ADDONS/mga-oxygen/addon-main.nas" "$ADDONS/mga-oxygen/Nasal/core.nas" \
    "$HERE/oxygen-driver/addon-main.nas" && ok "Nasal syntax" || bad "Nasal syntax"
  "$work/nasal-run" "$ADDONS/tests/nasal-fg-prelude.nas" "$ADDONS/mga-oxygen/Nasal/core.nas" "$HERE/oxygen-core-test.nas" \
    | tee "$work/unit.txt"
  grep -q "checks passed" "$work/unit.txt" && ok "core against the 1944 manual" || bad "core against the 1944 manual"
  for x in "$ADDONS"/mga-oxygen/*.xml "$HERE"/oxygen-driver/*.xml; do
    python3 -I -c 'import sys, xml.dom.minidom; xml.dom.minidom.parse(sys.argv[1])' "$x" && ok "XML $(basename "$x")" || bad "XML $x"
  done
}

run_fg() {   # name, seconds, add-on list, extra fgfs args...
  local name="$1" secs="$2" list="$3"; shift 3
  [[ -f "$BH/.fgfs/Aircraft/B-17/b17-set.xml" ]] || { bad "no B-17 in $BH/.fgfs/Aircraft"; return 1; }
  HOME="$BH" timeout "$secs" dbus-run-session -- xvfb-run -a -s "-screen 0 1280x800x24" \
    bash "$REPO/launcher/src/fgfs-mga" b17 fast --airport PHNL --addons "$list" -- \
    --disable-sound --timeofday=noon --wind=0@0 --disable-real-weather-fetch --geometry=1024x768 --log-level=info \
    --in-air --altitude=25000 --vc=150 --heading=80 \
    --prop:/sim/rendering/draw-mask/terrain=false --prop:/sim/rendering/draw-mask/models=false \
    --prop:/sim/rendering/draw-mask/clouds=false --prop:/sim/rendering/draw-mask/aircraft=false "$@" > "$work/$name.launcher.txt" 2>&1
  cp "$BH/.fgfs/fgfs.log" "$work/$name.fgfs.log" 2>/dev/null
  mkdir -p "$BH/.fgfs/Export/bench"; cp "$work/$name.fgfs.log" "$BH/.fgfs/Export/bench/oxygen-$name.fgfs.log" 2>/dev/null
}

bench() {
  run_fg bench 900 "$ADDONS/mga-oxygen $HERE/oxygen-driver" --fdm=null --prop:/sim/mga-oxygen/driver/speed-up=10 || return
  grep -h "oxygen-driver:\|mga-oxygen:" "$work/bench.fgfs.log" | sed 's/.*\(oxygen-driver:\|mga-oxygen:\)/\1/' | grep -v "^mga-oxygen: interphone" | head -80
  grep -c "mga-oxygen: interphone" "$work/bench.fgfs.log" | sed 's/^/interphone lines: /'
  grep -q "oxygen-driver: FAIL" "$work/bench.fgfs.log" && bad "bench scenario (a FAIL line above)"
  grep -qE "oxygen-driver: result ([0-9]+) of \1 passed" "$work/bench.fgfs.log" && ok "bench scenario" || bad "bench scenario incomplete"
  grep -E "Nasal runtime error|mga-oxygen: tick:" "$work/bench.fgfs.log" | grep -i oxygen | head -5 | sed 's/^/  /'
  grep -E "mga-oxygen: tick:|Nasal runtime error.*mga-oxygen" -q "$work/bench.fgfs.log" && bad "Nasal errors from mga-oxygen" || ok "no Nasal errors from mga-oxygen"
}

fly() {
  run_fg fly 420 "$ADDONS/mga-airstart $ADDONS/mga-oxygen $HERE/oxygen-driver" --prop:/sim/mga-oxygen/settings/check-interval-min=1 --prop:/sim/mga-oxygen/driver/fly-only=1
  grep -h "mga-oxygen:" "$work/fly.fgfs.log" | sed 's/.*mga-oxygen:/mga-oxygen:/' | head -30
  grep -q "mga-oxygen: ready" "$work/fly.fgfs.log" && ok "loads on the YASim B-17" || bad "did not load on the YASim B-17"
  grep -q "mga-oxygen: interphone .*Crew, oxygen check" "$work/fly.fgfs.log" && ok "oxygen check on the interphone in flight" || bad "no oxygen check in flight"
  grep -E "mga-oxygen: tick:|Nasal runtime error.*mga-oxygen" -q "$work/fly.fgfs.log" && bad "Nasal errors from mga-oxygen" || ok "no Nasal errors from mga-oxygen"
}

case "${1:-all}" in unit) unit ;; bench) bench ;; fly) fly ;; all) unit; bench; fly ;; *) echo "unit|bench|fly|all" >&2; exit 64 ;; esac
exit $fail
