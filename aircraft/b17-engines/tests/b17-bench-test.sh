#!/usr/bin/env bash
# B-17 engines tests (fgfs-mga, GPL-2.0-or-later).
#   bash b17-bench-test.sh unit            patch install/check/undo on a copy, XML, Nasal syntax, YASim solution
#   bash b17-bench-test.sh SCENARIO...     FlightGear's B-17 on the cloud bench through fgfs-mga, with the
#                                          patch installed: start perf25 climb ceiling feather airstart controls
#   bash b17-bench-test.sh all             unit, then every scenario
# Needs a bench from tests/bench/setup-fg-bench.sh with the FGAddon B-17 in BENCH/home/.fgfs/Aircraft/B-17
# (stock or patched: the scenarios install the patch there first). Scenario logs go to
# BENCH/home/.fgfs/Export/bench/b17-SCENARIO.fgfs.log.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG="$(cd "$HERE/.." && pwd)"
REPO="$(cd "$PKG/../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"; BH="$BENCH/home"
B17="$BH/.fgfs/Aircraft/B-17"
ADDONS="$REPO/launcher/addons"
export GALLIUM_OVERRIDE_CPU_CAPS="${GALLIUM_OVERRIDE_CPU_CAPS:-sse4.1}"
fail=0; ok() { printf 'PASS  %s\n' "$*"; }; bad() { printf 'FAIL  %s\n' "$*"; fail=1; }
work="$(mktemp -d)"; trap 'rm -rf -- "$work"' EXIT

unit() {
  [[ -f "$B17/b17-set.xml" ]] || { bad "no B-17 in $BH/.fgfs/Aircraft"; return; }
  python3 -I "$HERE/test_patch_b17.py" "$B17" && ok "patch install, check, reinstall, undo on a copy" || bad "patch tests"
  for x in "$PKG"/files/Models/mga-engine-controls/*.xml "$PKG"/files/Dialogs/*.xml "$HERE"/b17-driver/*.xml; do
    python3 -I -c 'import sys, xml.dom.minidom; xml.dom.minidom.parse(sys.argv[1])' "$x" && ok "XML $(basename "$x")" || bad "XML $x"
  done
  local inc=() libs=(-lSimGearCore)
  [[ -f "$BENCH/prefix-openal/lib/libSimGearCore.a" ]] && { inc=(-I"$BENCH/prefix-openal/include"); libs=("$BENCH/prefix-openal/lib/libSimGearCore.a"); }
  if gcc "${inc[@]}" -c "$ADDONS/tests/nasal-run.c" -o "$work/nr.o" && g++ "$work/nr.o" -o "$work/nasal-run" "${libs[@]}" -lz -lpthread; then
    "$work/nasal-run" --check "$PKG/files/Nasal/mga-b17-engines.nas" "$HERE/b17-driver/addon-main.nas" && ok "Nasal syntax" || bad "Nasal syntax"
  else bad "build nasal-run"; fi
  local Y; Y="$(find "$BENCH" -maxdepth 6 -type f -name yasim -path '*FDM/YASim*' | head -1)"
  if [[ -x "$Y" ]]; then
    "$Y" "$B17/Systems/b17-yasim.xml" > "$work/solve.txt" 2>&1
    grep -q "SOLUTION FAILURE" "$work/solve.txt" && bad "YASim solution: $(grep 'SOLUTION FAILURE' "$work/solve.txt")" || ok "YASim solves the patched B-17"
    sed -n '/Drag Coefficient/,/Approach Elevator/p' "$work/solve.txt" | sed 's/^/  /'
  else bad "no yasim tool in the bench build"; fi
}

run_fg() {   # name, seconds, extra fgfs args...
  local name="$1" secs="$2"; shift 2
  # On the ground the terrain has to be drawn: with it masked off the tiles never load and FlightGear holds the
  # flight model until they do, so nothing on the ground moves. In the air it can stay off (faster).
  local terrain=(--prop:/sim/rendering/draw-mask/terrain=false)
  [[ " $* " == *" --in-air "* ]] || terrain=()
  # models, clouds and the aircraft are not drawn (faster), except for the "look" run, which takes pictures
  local masks=(--prop:/sim/rendering/draw-mask/models=false --prop:/sim/rendering/draw-mask/clouds=false
               --prop:/sim/rendering/draw-mask/aircraft=false)
  [[ " $* " == *"scenario=look"* ]] && masks=()
  HOME="$BH" timeout "$secs" dbus-run-session -- xvfb-run -a -s "-screen 0 1280x800x24" \
    bash "$REPO/launcher/src/fgfs-mga" b17 fast --airport PHNL --addons "$ADDONS/mga-airstart $ADDONS/mga-oxygen $HERE/b17-driver" -- \
    --disable-sound --timeofday=noon --wind=0@0 --disable-real-weather-fetch --geometry=1024x768 --log-level=info \
    "${terrain[@]}" "${masks[@]}" "$@" > "$work/$name.launcher.txt" 2>&1
  mkdir -p "$BH/.fgfs/Export/bench"; cp "$BH/.fgfs/fgfs.log" "$work/$name.fgfs.log" 2>/dev/null; cp "$work/$name.launcher.txt" "$BH/.fgfs/Export/bench/b17-$name.launcher.txt" 2>/dev/null
  cp "$work/$name.fgfs.log" "$BH/.fgfs/Export/bench/b17-$name.fgfs.log" 2>/dev/null
}

scenario() {
  local sc="$1" secs air=()
  case "$sc" in
    start|controls|crank) secs=900 ;;
    look) secs=300 ;;
    perf25) secs=1500; air=(--in-air --altitude=25000 --vc=180 --heading=80) ;;
    climb) secs=2400; air=(--in-air --altitude=1000 --vc=130 --heading=80) ;;
    ceiling) secs=900; air=(--in-air --altitude=35000 --vc=120 --heading=80) ;;
    feather) secs=900; air=(--in-air --altitude=10000 --vc=160 --heading=80) ;;
    airstart) secs=600; air=(--in-air --altitude=25000 --vc=150 --heading=80) ;;
    probe) secs=300; air=(--in-air --altitude=25000 --vc=150 --heading=80) ;;
    *) echo "no scenario $sc" >&2; return 64 ;;
  esac
  if [[ -n "${NOPATCH:-}" ]]; then HOME="$BH" python3 -I "$PKG/patch_b17.py" undo "$B17" --backups "$BH/cosmic-fleet/backups" >/dev/null
  else HOME="$BH" python3 -I "$PKG/patch_b17.py" install "$B17" --backups "$BH/cosmic-fleet/backups" >/dev/null || { bad "install the patch"; return; }; fi
  local su=8; [[ "$sc" == start || "$sc" == controls || "$sc" == crank ]] && su=2
  [[ "$sc" == look ]] && su=1
  run_fg "$sc" "$secs" "${air[@]}" --prop:/sim/b17-test/scenario="$sc" --prop:/sim/b17-test/speed-up="$su"
  grep -h "b17-driver:\|mga-b17:" "$work/$sc.fgfs.log" | sed 's/.*\(b17-driver:\|mga-b17:\)/\1/' | head -120
  grep -q "b17-driver: FAIL" "$work/$sc.fgfs.log" && bad "$sc (a FAIL line above)"
  grep -qE "b17-driver: result ([0-9]+) of \1 passed" "$work/$sc.fgfs.log" && ok "$sc" || bad "$sc incomplete"
  if grep -E -A1 "Nasal runtime error|Nasal parse error" "$work/$sc.fgfs.log" | grep -qi "mga-b17\|b17-driver"; then
    grep -E -A2 "Nasal runtime error|Nasal parse error" "$work/$sc.fgfs.log" | head -8 | sed 's/^/  /'; bad "Nasal errors in $sc"
  else ok "no Nasal errors from the engine system in $sc"; fi
}

case "${1:-all}" in
  unit) unit ;;
  all) unit; for s in controls start airstart feather perf25 ceiling climb; do scenario "$s"; done ;;
  *) for s in "$@"; do scenario "$s"; done ;;
esac
exit $fail
