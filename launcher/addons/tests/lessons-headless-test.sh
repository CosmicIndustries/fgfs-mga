#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2012  # test helpers use a && b || c on purpose; result names are ours
# End-to-end test of the mga-lessons add-on in a headless FlightGear (fgfs-mga, GPL-2.0-or-later).
#
#   bash launcher/addons/tests/lessons-headless-test.sh [good|sloppy|hold|auto|xc|ils|unit|all]
#
# unit    builds nasal-run against libSimGearCore (SimGear's own Nasal interpreter), checks the
#         syntax of every add-on file and runs the scoring, radar live-weather and E6B unit tests.
# good    flies one left traffic pattern to the lesson's numbers in the c172p with the test-only
#         lessons-driver add-on and expects "meets-standard".
# sloppy  flies the same pattern 250 ft high on downwind, fast on final and long; expects
#         "not-yet" with exactly those criteria missed.
# hold    starts at 3,000 ft and flies a shortened straight-and-level drill (a copy of the lesson
#         in the user lesson folder, which also tests that folder) with a slow climb built in;
#         expects the coach to have spoken and the drift to show in the result.
# auto    plays two scripted straight-in autorotations with the null flight model (the
#         lessons-auto-driver add-on and a test copy of the R22 lesson that reads its rotor speed
#         and power switch from test properties): one to the R22 POH numbers (expects
#         "meets-standard") and one fast, with the rotor low, landing long (expects "not-yet"
#         with exactly glide airspeed, glide rotor speed and landing point missed).
# xc      plays two scripted cross-countries the same way (a test copy of the Warrior
#         cross-country routed Honolulu, a fix 4 nm west, Kalaeloa at 1,500 ft, real time): one on
#         the line and on time (expects "meets-standard"), one slow, high and 4 nm off the second
#         leg (expects exactly route, checkpoint ETA and cruise altitude missed).
# ils     plays two scripted ILS approaches the same way (a test copy of the KMCN ILS lesson set
#         up for PHNL ILS 04R; the driver tunes NAV1 and FlightGear's own nav radio moves the
#         needles): one on the localizer and glideslope to a landing (expects "meets-standard"),
#         one 250 ft high at the intercept, 0.4 nm right and 250 ft high mid-final at 75/100 kt,
#         going missed at the DA (expects exactly intercept altitude, final localizer, final
#         glideslope and final airspeed missed).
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
    if "$work/nasal-run" --check "$ADD"/mga-lessons/addon-main.nas "$ADD"/mga-lessons/Nasal/*.nas "$ADD"/tests/lessons-driver/addon-main.nas "$ADD"/tests/lessons-auto-driver/addon-main.nas; then ok "Nasal syntax"; else bad "Nasal syntax"; fi
    if "$work/nasal-run" "$HERE/nasal-fg-prelude.nas" "$ADD/mga-lessons/Nasal/score.nas" "$HERE/lessons-score-test.nas"; then ok "scoring unit tests"; else bad "scoring unit tests"; fi
    if "$work/nasal-run" "$HERE/nasal-fg-prelude.nas" "$ADD/mga-wxradar/Nasal/live.nas" "$HERE/wxradar-live-test.nas"; then ok "radar live-weather unit tests"; else bad "radar live-weather unit tests"; fi
    if "$work/nasal-run" "$HERE/nasal-fg-prelude.nas" "$ADD/mga-efb/Nasal/e6b.nas" "$HERE/efb-e6b-test.nas"; then ok "E6B unit tests"; else bad "E6B unit tests"; fi
    if "$work/nasal-run" --check "$ADD"/mga-wxradar/Nasal/*.nas "$ADD"/mga-efb/addon-main.nas "$ADD"/mga-efb/Nasal/*.nas "$ADD"/mga-fdlas/Nasal/*.nas "$ADD"/tests/wxradar-live-check/addon-main.nas; then ok "radar, flight bag and FDLAS Nasal syntax"; else bad "radar, flight bag and FDLAS Nasal syntax"; fi
  else
    if [[ -n "${REQUIRE_NASAL:-}" ]]; then bad "could not build nasal-run: $(head -3 "$work/cc.err")"
    else echo "SKIP  Nasal syntax and unit tests (no libSimGearCore to build nasal-run)"; fi
  fi
  if command -v xmllint >/dev/null; then
    local x=0; for f in "$ADD"/mga-lessons/*.xml "$ADD"/mga-lessons/lessons/*.xml "$ADD"/mga-lessons/lessons/fleet/*.xml "$ADD"/mga-fdlas/config/aircraft/*.xml "$ADD"/mga-efb/data/*.xml "$ADD"/tests/lessons-driver/*.xml "$ADD"/tests/lessons-auto-driver/*.xml; do xmllint --noout "$f" || x=1; done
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
    "$FGFS" --fg-root="$FG_ROOT" --aircraft=c172p --addon="$ADD/mga-lessons" --addon="$ADD/tests/${DRIVER:-lessons-driver}" \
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
if [[ "$WHAT" == auto || "$WHAT" == all ]]; then
  for m in auto-good auto-bad; do
    mkdir -p "$work/home-$m/Export/mga-lessons/lessons"
    sed -e 's|<rotor-rpm-property type="string">/rotors/main/rpm</rotor-rpm-property>|<rotor-rpm-property type="string">/sim/lessons-test/rotor-rpm</rotor-rpm-property>|' \
        -e 's|<property type="string">/engines/engine/clutch-engaged</property>|<property type="string">/sim/lessons-test/power</property>|' \
        -e 's|<aircraft-match type="string">R22</aircraft-match>|<aircraft-match type="string">c172p</aircraft-match>|' \
        -e 's|<title type="string">R22 straight-in autorotation</title>|<title type="string">R22 autorotation test copy</title>|' \
        "$ADD/mga-lessons/lessons/r22-autorotation.xml" > "$work/home-$m/Export/mga-lessons/lessons/r22-autorotation.xml"
    if DRIVER=lessons-auto-driver fly "$m" --fdm=null --airport="$AIRPORT" --runway="$RUNWAY" \
         --prop:/sim/mga-lessons/autostart=r22-autorotation; then
      home="$work/home-$m"
      grep -o "lessons-test: touchdown.*" "$home/fgfs.log" | head -1
      if [[ $m == auto-good ]]; then check_flight "$m" meets-standard
      else check_flight "$m" not-yet glide-airspeed glide-rotor-rpm landing-point; fi
      python3 - "$home"/Export/mga-lessons/*-r22-autorotation.json "$m" <<'PY' && ok "$m: phases, rotor limits and coaching" || bad "$m: phases/limits/coach"
import json, sys
r = json.load(open(sys.argv[1])); m = sys.argv[2]; met = r["metrics"]
assert [p["phase"] for p in r["phases"]] == ["entry", "glide", "flare", "terminated"], r["phases"]
assert r["airport"]["runway"] == "04L", r["airport"]       # not the parallel 04R
assert "R22 autorotation test copy" == r["lesson"]["title"]
assert abs(met["rotor-rpm-lowest-pct"] - (93 if m == "auto-bad" else 95)) < 0.6, met["rotor-rpm-lowest-pct"]
assert abs(met["rotor-rpm-highest-pct"] - 108) < 0.6, met["rotor-rpm-highest-pct"]
assert 650 < met["entry-agl-ft"] < 710, met["entry-agl-ft"]
assert met["termination"] == "touchdown"
d = met["termination-from-point-ft"]
assert (d < 120) if m == "auto-good" else (d > 600), d
if m == "auto-bad": assert len(r["coaching"]) >= 1, r["coaching"]
print(m, "lands", round(d), "ft from the point; lowest rotor", round(met["rotor-rpm-lowest-pct"]), "%; coach spoke", len(r["coaching"]), "time(s)")
PY
    fi
  done
fi
if [[ "$WHAT" == xc || "$WHAT" == all ]]; then
  for m in xc-good xc-bad; do
    mkdir -p "$work/home-$m/Export/mga-lessons/lessons"
    python3 - "$ADD/mga-lessons/lessons/warrior-xc-kezm-kmcn.xml" "$work/home-$m/Export/mga-lessons/lessons/warrior-xc-kezm-kmcn.xml" <<'PY'
import re, sys
t = open(sys.argv[1]).read()
t = re.sub(r"<waypoint>.*?</waypoint>\s*", "", t, flags=re.S)
wps = ('<waypoint><airport type="string">PHNL</airport><name type="string">Honolulu</name></waypoint>\n        '
       '<waypoint><lat type="double">21.3334</lat><lon type="double">-157.9957</lon><name type="string">Ewa fix</name></waypoint>\n        '
       '<waypoint><airport type="string">PHJR</airport><name type="string">Kalaeloa</name></waypoint>\n        ')
t = t.replace("<land ", wps + "<land ", 1)
t = t.replace(">4500</cruise-altitude-ft>", ">1500</cruise-altitude-ft>").replace(">12</descent-nm>", ">3</descent-nm>")
t = t.replace(">2</departure-nm>", ">1</departure-nm>")
t = t.replace(">PA28-161</aircraft-match>", ">c172p</aircraft-match>")
t = t.replace("<title type=\"string\">Warrior cross-country KEZM to KMCN via Cochran</title>", "<title type=\"string\">Cross-country test copy</title>")
open(sys.argv[2], "w").write(t)
PY
    if DRIVER=lessons-auto-driver fly "$m" --fdm=null --airport=PHNL --runway="$RUNWAY" \
         --prop:/sim/mga-lessons/autostart=warrior-xc-kezm-kmcn; then
      home="$work/home-$m"
      if [[ $m == xc-good ]]; then check_flight "$m" meets-standard
      else check_flight "$m" not-yet on-route checkpoint-eta cruise-altitude; fi
      python3 - "$home"/Export/mga-lessons/*-warrior-xc-kezm-kmcn.json "$m" <<'PY' && ok "$m: route, checkpoints and landing" || bad "$m: route/checkpoints"
import json, sys
r = json.load(open(sys.argv[1])); m = sys.argv[2]; met = r["metrics"]
assert r["lesson"]["title"] == "Cross-country test copy"
assert [p["phase"] for p in r["phases"]] == ["enroute", "arrival"], r["phases"]
cps = met["checkpoints"]
assert [c["name"] for c in cps] == ["Ewa fix", "Kalaeloa"], cps
assert met.get("landed") == 1 and r["outcome"] == "complete"
assert r["airport"] == {"icao": "PHNL", "destination": "PHJR"}, r["airport"]
w = met["checkpoint-eta-worst-min"]
assert (w < 0.5) if m == "xc-good" else (5 < w < 8.5), w
if m == "xc-bad": assert len(r["coaching"]) >= 1, r["coaching"]
print(m, "checkpoints", [(c["name"], round(c["eta_error_min"], 1)) for c in cps], "coach spoke", len(r["coaching"]), "time(s)")
PY
    fi
  done
fi
if [[ "$WHAT" == ils || "$WHAT" == all ]]; then
  for m in ${ILS_MODES:-ils-good ils-bad}; do
    mkdir -p "$work/home-$m/Export/mga-lessons/lessons"
    # test copy: PHNL ILS 04R (IIUM 110.5, magnetic course 043), intercept 1,800 ft, DA 213
    sed -e 's|>109.5</frequency-mhz>|>110.5</frequency-mhz>|' -e 's|>I-MCN</ident>|>IIUM</ident>|' \
        -e 's|>54</course-deg>|>43</course-deg>|' -e 's|<runway type="string">05</runway>|<runway type="string">04R</runway>|' \
        -e 's|>345</tdze-ft>|>13</tdze-ft>|' -e 's|>545</da-ft>|>213</da-ft>|' -e 's|>2000</faf-altitude-ft>|>1800</faf-altitude-ft>|' \
        -e 's|<airport type="string">KMCN</airport>|<airport type="string">PHNL</airport>|' \
        -e 's|>PA28-161</aircraft-match>|>c172p</aircraft-match>|' \
        -e 's|<title type="string">Warrior ILS RWY 5 at KMCN</title>|<title type="string">ILS test copy</title>|' \
        "$ADD/mga-lessons/lessons/warrior-ils-kmcn.xml" > "$work/home-$m/Export/mga-lessons/lessons/warrior-ils-kmcn.xml"
    if DRIVER=lessons-auto-driver fly "$m" --fdm=null --airport=PHNL --runway=04R \
         --prop:/sim/mga-lessons/autostart=warrior-ils-kmcn; then
      home="$work/home-$m"
      grep -o "lessons-test: trace.*" "$home/fgfs.log" | head -40
      if [[ $m == ils-good ]]; then check_flight "$m" meets-standard
      else check_flight "$m" not-yet intercept-altitude final-localizer final-glideslope final-airspeed; fi
      python3 - "$home"/Export/mga-lessons/*-warrior-ils-kmcn.json "$m" <<'PY' && ok "$m: phases, needles and the DA" || bad "$m: phases/needles/DA"
import json, sys
r = json.load(open(sys.argv[1])); m = sys.argv[2]; met = r["metrics"]
assert r["lesson"]["title"] == "ILS test copy"
assert [p["phase"] for p in r["phases"]] == ["intermediate", "final", "decision"], r["phases"]
assert r["airport"]["runway"] == "04R" and r["target"]["navaid"] == "IIUM", (r["airport"], r["target"])
assert met["tuned-identified"] == 1 and r["outcome"] == "complete"
if m == "ils-good":
    assert met["final-loc-max"] < 0.25 and met["final-gs-max"] < 0.3, (met["final-loc-max"], met["final-gs-max"])
    assert abs(met["gs-intercept-alt-dev-ft"]) < 60, met["gs-intercept-alt-dev-ft"]
    assert met["went-missed"] == 0 and 0 < met["touchdown-past-threshold-ft"] < 3000, met
    assert abs(met["final-mean-vs-fpm"] - met["glideslope-vs-fpm"]) < 60, (met["final-mean-vs-fpm"], met["glideslope-vs-fpm"])
else:
    assert met["final-loc-max"] > 0.75 and met["final-gs-max"] > 0.75, (met["final-loc-max"], met["final-gs-max"])
    assert met["went-missed"] == 1 and met["lowest-below-da-ft"] < 60, met
    assert len(r["coaching"]) >= 1 and any(c["cue"].startswith("loc-") for c in r["coaching"]), r["coaching"]
print(m, "loc max", round(met["final-loc-max"], 2), "gs max", round(met["final-gs-max"], 2), "intercept", round(met["gs-intercept-alt-dev-ft"]),
      "ft; coach spoke", len(r["coaching"]), "time(s):", [c["cue"] for c in r["coaching"]][:6])
PY
    fi
  done
fi
exit "$fail"
