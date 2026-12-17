#!/usr/bin/env bash
# End-to-end test of the mga-fdlas add-on in a headless FlightGear (fgfs-mga, GPL-2.0-or-later).
#
#   bash launcher/addons/tests/fdlas-headless-test.sh [FDLAS_SRC]
#
# FDLAS_SRC is an Open-FOQA checkout (the fdlas Python package); without it the recording is only
# checked for shape. Needs fgfs (2020.3 or newer) with its c172p, xvfb-run and dbus-run-session.
# It flies one circuit in the c172p with the test-only fdlas-driver add-on on a virtual X display,
# so it never touches a real screen. On the ROCK 5B+ fly with fgfs-mga instead: mga-fdlas is in
# its default add-on list.
#
# Checks: Nasal syntax (if libSimGearCore is installed), that the add-on loads and records, that the
# driver finishes the circuit, that every record passes the FDLAS v0.1 schema, that the analysis
# finds one takeoff and one landing, and that the add-on's live landing summary agrees with it.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADD="$(cd "$HERE/.." && pwd)"
FDLAS_SRC="${1:-${FDLAS_SRC:-}}"
FGFS="${FGFS:-$(command -v fgfs || echo /usr/games/fgfs)}"
FG_ROOT="${FG_ROOT:-/usr/share/games/flightgear}"
AIRPORT="${AIRPORT:-PHNL}"; RUNWAY="${RUNWAY:-08L}"
fail=0
ok() { printf 'PASS  %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; fail=1; }

# 1. Nasal syntax with SimGear's own parser
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT
if gcc -c "$HERE/nasal-check.c" -o "$work/nc.o" 2>/dev/null && g++ "$work/nc.o" -o "$work/nasal-check" -lSimGearCore -lz -lpthread 2>/dev/null; then
  if "$work/nasal-check" "$ADD"/mga-fdlas/addon-main.nas "$ADD"/mga-fdlas/Nasal/*.nas "$ADD"/tests/fdlas-driver/addon-main.nas; then ok "Nasal syntax"; else bad "Nasal syntax"; fi
else
  echo "SKIP  Nasal syntax (no libSimGearCore to build nasal-check)"
fi

# 2. fly the circuit
[[ -x "$FGFS" && -d "$FG_ROOT/Aircraft/c172p" ]] || { echo "SKIP  flight (no fgfs or no c172p in $FG_ROOT)"; exit "$fail"; }
for t in xvfb-run dbus-run-session; do command -v "$t" >/dev/null || { echo "SKIP  flight (no $t)"; exit "$fail"; }; done
home="$work/fghome"; mkdir -p "$home"
echo "....  flying a circuit at $AIRPORT (several minutes with software rendering)"
FG_HOME="$home" timeout "${FLIGHT_TIMEOUT:-1500}" dbus-run-session -- xvfb-run -a -s "-screen 0 800x600x24" \
  "$FGFS" --fg-root="$FG_ROOT" --aircraft=c172p --airport="$AIRPORT" --runway="$RUNWAY" \
  --addon="$ADD/mga-fdlas" --addon="$ADD/tests/fdlas-driver" --prop:/sim/fdlas/profile=pa28 \
  --disable-sound --disable-terrasync --disable-real-weather-fetch --timeofday=noon --geometry=640x480 \
  --disable-ai-traffic --wind=0@0 --log-level=info > "$work/fgfs.out" 2>&1
log="$home/fgfs.log"
grep -q "mga-fdlas: recording to" "$log" && ok "add-on loaded and recording" || bad "add-on did not start recording"
grep -q "fdlas-test: phase done" "$log" && ok "test circuit flown" || bad "test circuit not finished (see $log)"
if grep -E "mga-fdlas.*(stopped|could not)|addon-main.nas.*(error|boolean context)" "$log"; then bad "add-on errors in fgfs.log"; else ok "no add-on errors"; fi
run="$(ls "$home"/Export/fdlas/*.jsonl 2>/dev/null | head -1)"
[[ -n "$run" ]] && ok "recording $(wc -l < "$run") samples" || { bad "no recording"; exit 1; }
python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "${run%.jsonl}.meta.json" && ok "sidecar is JSON" || bad "sidecar"
[[ -n "${KEEP_RUN:-}" ]] && cp "$run" "${run%.jsonl}.meta.json" "$home/Export/fdlas-test-driver.xml" "$KEEP_RUN"/ && echo "kept the recording in $KEEP_RUN"

# 3. analysis
if [[ -z "$FDLAS_SRC" ]]; then echo "SKIP  schema and analysis (no FDLAS_SRC)"; exit "$fail"; fi
PYTHONPATH="$FDLAS_SRC/src" python3 -m fdlas validate "$run" && ok "schema" || bad "schema"
PYTHONPATH="$FDLAS_SRC/src" python3 -m fdlas analyze "$run" --json "$work/a.json" > "$work/a.txt" && ok "analysis ran" || bad "analysis"
python3 - "$work/a.json" "$home/Export/fdlas-test-driver.xml" <<'PY' && ok "analysis matches the live monitor" || bad "analysis vs live monitor"
import json, sys, xml.etree.ElementTree as ET
ev = json.load(open(sys.argv[1]))["events"]
to = [e for e in ev if e["type"] == "takeoff"]
ld = [e for e in ev if e["type"] == "landing"]
assert len(to) == 1 and len(ld) == 1, [e["type"] for e in ev]
live = ET.parse(sys.argv[2]).getroot().find("last-landing")
peak = ld[0]["metrics"]["peak_nz_g"]["value"]
assert abs(peak - float(live.findtext("peak-nz-g"))) < 0.02, (peak, live.findtext("peak-nz-g"))
assert ld[0]["metrics"]["bounce_count"]["value"] == int(live.findtext("bounces"))
sink = ld[0]["metrics"]["sink_rate_mps"]["value"] * 196.850394
assert abs(sink - float(live.findtext("sink-rate-fpm"))) < 30, (sink, live.findtext("sink-rate-fpm"))
print(open(sys.argv[1].replace("a.json", "a.txt")).read())
PY
exit "$fail"
