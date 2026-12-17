#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2012  # test helpers use a && b || c on purpose; result names are ours
# End-to-end test of the mga-lessons add-on in a headless FlightGear (fgfs-mga, GPL-2.0-or-later).
#
#   bash launcher/addons/tests/lessons-headless-test.sh [good|sloppy|hold|unit|all]
#
# unit    builds nasal-run against libSimGearCore (SimGear's own Nasal interpreter), checks the
#         syntax of every add-on file and runs the scoring unit tests (lessons-score-test.nas).
# good    flies one left traffic pattern to the lesson's numbers in the c172p with the test-only
#         lessons-driver add-on and expects "meets-standard".
# sloppy  flies the same pattern 250 ft high on downwind, fast on final and long; expects
#         "not-yet" with exactly those criteria missed.
# hold    starts at 3,000 ft and flies a shortened straight-and-level drill (a copy of the lesson
#         in the user lesson folder, which also tests that folder) with a slow climb built in;
#         expects the coach to have spoken and the drift to show in the result.
# Needs fgfs 2020.3 or newer with its c172p, xvfb-run and dbus-run-session for the flights,
# libsimgear-dev for unit. Flights run on a virtual X display with scenery drawing switched off
# (the flight model and terrain elevation are unchanged), never on the board's screen. On the
# ROCK 5B+ fly with fgfs-mga instead.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADD="$(cd "$HERE/.." && pwd)"
WHAT="${1:-all}"
FGFS="${FGFS:-$(command -v fgfs || echo /usr/games/fgfs)}"
FG_ROOT="${FG_ROOT:-/usr/share/games/flightgear}"
AIRPORT="${AIRPORT:-PHNL}"; RUNWAY="${RUNWAY:-04L}"   # 6,950 ft, close to KEZM 2/20 (6,506 ft)
fail=0
ok() { printf 'PASS  %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; fail=1; }
work="$(mktemp -d)"
trap '[[ -n "${KEEP_WORK:-}" ]] && echo "kept $work" || rm -rf -- "$work"' EXIT

unit() {
  if gcc -c "$HERE/nasal-run.c" -o "$work/nr.o" 2>"$work/cc.err" && g++ "$work/nr.o" -o "$work/nasal-run" -lSimGearCore -lz -lpthread 2>>"$work/cc.err"; then
    if "$work/nasal-run" --check "$ADD"/mga-lessons/addon-main.nas "$ADD"/mga-lessons/Nasal/*.nas "$ADD"/tests/lessons-driver/addon-main.nas; then ok "Nasal syntax"; else bad "Nasal syntax"; fi
    if "$work/nasal-run" "$HERE/nasal-fg-prelude.nas" "$ADD/mga-lessons/Nasal/score.nas" "$HERE/lessons-score-test.nas"; then ok "scoring unit tests"; else bad "scoring unit tests"; fi
  else
    if [[ -n "${REQUIRE_NASAL:-}" ]]; then bad "could not build nasal-run: $(head -3 "$work/cc.err")"
    else echo "SKIP  Nasal syntax and unit tests (no libSimGearCore to build nasal-run)"; fi
  fi
  if command -v xmllint >/dev/null; then
    local x=0; for f in "$ADD"/mga-lessons/*.xml "$ADD"/mga-lessons/lessons/*.xml "$ADD"/tests/lessons-driver/*.xml; do xmllint --noout "$f" || x=1; done
    (( x )) && bad "XML well-formed" || ok "XML well-formed"
  fi
}

# fly MODE [extra fgfs args...]: leaves the FG home in $work/home-MODE
fly() {
  local mode="$1"; shift
  [[ -x "$FGFS" && -d "$FG_ROOT/Aircraft/c172p" ]] || { echo "SKIP  $mode flight (no fgfs or no c172p in $FG_ROOT)"; return 2; }
  for t in xvfb-run dbus-run-session; do command -v "$t" >/dev/null || { echo "SKIP  $mode flight (no $t)"; return 2; }; done
  local home="$work/home-$mode"; mkdir -p "$home"
  echo "....  flying '$mode' (several minutes)"
  FG_HOME="$home" timeout "${FLIGHT_TIMEOUT:-1800}" dbus-run-session -- xvfb-run -a -s "-screen 0 640x480x24" \
    "$FGFS" --fg-root="$FG_ROOT" --aircraft=c172p --addon="$ADD/mga-lessons" --addon="$ADD/tests/lessons-driver" \
    --prop:/sim/lessons-test/mode="$mode" --prop:/sim/mga-lessons/popups=false \
    --prop:/sim/rendering/draw-mask/terrain=false --prop:/sim/rendering/draw-mask/models=false \
    --prop:/sim/rendering/draw-mask/clouds=false --prop:/sim/rendering/draw-mask/aircraft=false \
    --disable-sound --disable-terrasync --disable-real-weather-fetch --timeofday=noon --geometry=320x240 \
    --disable-ai-traffic --wind=0@0 --log-level=info "$@" > "$work/fgfs-$mode.out" 2>&1
  [[ -n "${KEEP_RUN:-}" ]] && mkdir -p "$KEEP_RUN" && cp -r "$home/Export" "$KEEP_RUN/export-$mode" && cp "$home/fgfs.log" "$KEEP_RUN/fgfs-$mode.log"
  return 0
}

check_flight() {
  local mode="$1" want="$2"; shift 2
  local home="$work/home-$mode" log="$work/home-$mode/fgfs.log"
  grep -q "mga-lessons: .* lessons (" "$log" && ok "$mode: add-on loaded" || bad "$mode: add-on not loaded"
  if grep -E "mga-lessons: (stopped|could not)|lessons-test: driver error" "$log"; then bad "$mode: errors in fgfs.log"; else ok "$mode: no add-on errors"; fi
  grep -q "lessons-test: key4 name=Ctrl-D .*mgaLessons.toggle" "$log" && ok "$mode: Ctrl-D bound to the lesson coach" || bad "$mode: Ctrl-D not bound to the coach ($(grep -o 'lessons-test: key4.*' "$log" | head -1))"
  grep -q "lessons-test: phase done" "$log" && ok "$mode: driver finished" || bad "$mode: driver did not finish (phase $(grep -o 'lessons-test: phase [a-z]*' "$log" | tail -1))"
  local res; res="$(ls "$home"/Export/mga-lessons/*.json 2>/dev/null | head -1)"
  [[ -n "$res" ]] || { bad "$mode: no result file"; return; }
  python3 "$ADD/mga-lessons/tools/lesson_report.py" --check "$res" && ok "$mode: result matches the schema" || bad "$mode: schema"
  python3 "$ADD/mga-lessons/tools/lesson_report.py" "$res"
  python3 - "$res" "$home/Export/mga-lessons/history.jsonl" "$want" "$@" <<'PY' && ok "$mode: graded as expected ($want)" || bad "$mode: grading"
import json, sys
res = json.load(open(sys.argv[1])); hist = [json.loads(l) for l in open(sys.argv[2])]
want = sys.argv[3]; expect_missed = set(sys.argv[4:])
assert res["grade"] == want, (res["grade"], want)
missed = {c["id"] for c in res["criteria"] if c["graded"] and c["kind"] != "report" and not c["pass"]}
if want == "not-yet": assert missed == expect_missed, (missed, expect_missed)
if want == "meets-standard": assert not missed, missed
assert len(hist) == 1 and hist[0]["grade"] == want and set(hist[0]["missed"]) == missed, hist
PY
}

case "$WHAT" in
  unit|all) unit ;;
esac
if [[ "$WHAT" == good || "$WHAT" == all ]]; then
  fly good --airport="$AIRPORT" --runway="$RUNWAY" --prop:/sim/mga-lessons/autostart=warrior-pattern && check_flight good meets-standard
fi
if [[ "$WHAT" == sloppy || "$WHAT" == all ]]; then
  fly sloppy --airport="$AIRPORT" --runway="$RUNWAY" --prop:/sim/mga-lessons/autostart=warrior-pattern \
    && check_flight sloppy not-yet downwind-altitude final-airspeed touchdown-point
fi
if [[ "$WHAT" == hold || "$WHAT" == all ]]; then
  mkdir -p "$work/home-hold/Export/mga-lessons/lessons"
  sed -e 's|<duration-s type="double">600</duration-s>|<duration-s type="double">90</duration-s>|' \
      -e 's|<title type="string">Straight-and-level cruise drill (10 min)</title>|<title type="string">Straight-and-level test copy (90 s)</title>|' \
      "$ADD/mga-lessons/lessons/straight-and-level.xml" > "$work/home-hold/Export/mga-lessons/lessons/straight-and-level.xml"
  # the driver starts the lesson itself (through /sim/mga-lessons/start) once it is level
  if fly hold --airport="$AIRPORT" --altitude=3000 --vc=100 --heading=90 --in-air; then
    check_flight hold meets-standard
    log="$work/home-hold/fgfs.log"
    grep -q "Straight-and-level test copy" "$work/home-hold/Export/mga-lessons/"*.json && ok "hold: user lesson folder replaced the built-in lesson" || bad "hold: user lesson not used"
    python3 - "$work/home-hold/Export/mga-lessons/"*-straight-and-level.json "$work/home-hold/Export/lessons-test-driver.xml" <<'PY' && ok "hold: drift and coaching recorded" || bad "hold: drift/coach"
import json, sys, xml.etree.ElementTree as ET
r = json.load(open(sys.argv[1]))
vs = r["metrics"]["mean-vs-fpm"]
assert 20 < vs < 200, vs                    # the driver climbs 150 fpm for 50 s of the 90-s lesson
n = int(ET.parse(sys.argv[2]).getroot().findtext("mga-lessons/cue-count") or 0)
assert n >= 1 and len(r["coaching"]) == n, (n, len(r["coaching"]))
print("mean vs", round(vs), "fpm; the coach spoke", n, "time(s), first:", r["coaching"][0]["text"])
PY
  fi
fi
exit "$fail"
