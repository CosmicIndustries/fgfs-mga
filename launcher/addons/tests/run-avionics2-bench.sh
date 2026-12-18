#!/usr/bin/env bash
# Avionics round 2 check on the cloud test bench (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
#   bash run-avionics2-bench.sh AIRCRAFT [TESTS] [SHOT]
#     AIRCRAFT  fgfs-mga aircraft word: archer, seminole-nxi, arrow, at502b ...
#     TESTS     "nxi gtn lightbar" (default) or any of them
#     SHOT      a PNG path: keep FlightGear open after the checks, draw the scene, show the PFD in a window and
#               save a screenshot of the virtual screen there (needs ImageMagick's import). Not working yet:
#               import can't open xvfb-run's display (2026-12-17, needs its Xauthority).
# Copies this checkout's PA28 and SenecaII overlays, Cosmic-AT502B/AT802 and the add-ons under test into the
# bench home first. Launched through this checkout's launcher/src/fgfs-mga, like the board. Exit 0 = no FAIL.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REPO="$(cd "$HERE/../../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"; BH="$BENCH/home"
AC="${1:-archer}"; TESTS="${2:-nxi gtn lightbar}"; SHOT="${3:-}"
ADD="$BH/.fgfs/FlightGear-2024.1-Addons-MGA"; mkdir -p "$ADD" "$BH/.fgfs/Aircraft"
for a in mga-gtn mga-lightbar mga-efb; do rm -rf "${ADD:?}/$a"; cp -r "$REPO/launcher/addons/$a" "$ADD/$a"; done
cp -r "$REPO/aircraft/fleet-round/built/PA28/." "$BH/.fgfs/Aircraft/PA28/"
[[ -d "$BH/.fgfs/Aircraft/SenecaII" ]] && cp -r "$REPO/aircraft/fleet-round/built/SenecaII/." "$BH/.fgfs/Aircraft/SenecaII/"
for a in Cosmic-AT502B Cosmic-AT802; do rm -rf "${BH:?}/.fgfs/Aircraft/$a"; cp -r "$REPO/aircraft/fleet-round/built/$a" "$BH/.fgfs/Aircraft/$a"; done
LOG="$BH/.fgfs/av2-$AC.log"
draw=(--prop:/sim/rendering/draw-mask/terrain=false --prop:/sim/rendering/draw-mask/models=false
      --prop:/sim/rendering/draw-mask/clouds=false --geometry=640x480)
keep=0
if [[ -n "$SHOT" ]]; then keep=1; draw=(--geometry=1280x900); fi
HOME="$BH" timeout 900 dbus-run-session -- xvfb-run -n 97 -s "-screen 0 1280x900x24" \
  bash "$REPO/launcher/src/fgfs-mga" "$AC" fast --airport PHNL --runway 08L \
  --addons "mga-gtn mga-lightbar mga-efb $HERE/avionics2-check" -- \
  --disable-sound --timeofday=noon --wind=0@0 --disable-real-weather-fetch --log-level=info \
  --telnet=5401 "--prop:/sim/av2/tests=$TESTS" "--prop:/sim/av2/keep=$keep" "${draw[@]}" > "$LOG.launcher" 2>&1 &
pid=$!
if [[ -n "$SHOT" ]]; then
  # fgfs.log is written in blocks; the launcher's own log has each line at once.
  for i in $(seq 1 180); do grep -q "AV2CHECK DONE" "$LOG.launcher" 2>/dev/null && break; sleep 2; done
  sleep "${SHOT_WAIT:-25}"
  DISPLAY=:97 import -window root "$SHOT" 2>&1 && echo "screenshot: $SHOT"
  pkill -f "fgfs.*av2/keep=1" ; sleep 3
fi
wait $pid; rc=$?
cp "$BH/.fgfs/fgfs.log" "$LOG" 2>/dev/null
grep -h "AV2CHECK\|Cosmic glass\|mga-gtn\|mga-lightbar" "$LOG" | sed 's/.*\(AV2CHECK\|Cosmic glass\|mga-gtn\|mga-lightbar\)/\1/' 
grep -n "Nasal runtime error\|Nasal parse error" "$LOG" | head -20
echo "fgfs-mga exit $rc; log $LOG"
grep -q "AV2CHECK DONE pass=[0-9]* fail=0" "$LOG"
