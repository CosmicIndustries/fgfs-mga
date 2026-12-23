#!/usr/bin/env bash
# Weather radar live-weather check on the cloud test bench (fgfs-mga, GPL-2.0-or-later), 2026-12-23.
#   bash run-wxradar-live-bench.sh [rain|dry|aw]
#     rain  basic weather, METAR heavy rain under an overcast: expects echoes
#     dry   basic weather, clear METAR: expects none
#     aw    Advanced Weather started from a thunderstorm METAR: expects echoes from its rain volumes
# Copies this checkout's mga-wxradar into the bench home and flies through this checkout's fgfs-mga, like the
# board, with the test-only wxradar-live-check add-on, which logs WXCHECK lines and quits. Exit 0 = no FAIL.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REPO="$(cd "$HERE/../../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"; BH="$BENCH/home"
CASE="${1:-rain}"
ADD="$BH/.fgfs/FlightGear-2024.1-Addons-MGA"; mkdir -p "$ADD"
rm -rf "${ADD:?}/mga-wxradar"; cp -r "$REPO/launcher/addons/mga-wxradar" "$ADD/mga-wxradar"
expect=rain; extra=()
case "$CASE" in
  rain) metar="PHNL 011200Z 08010KT 3SM +RA BKN015 OVC030 22/20 A2990" ;;
  dry)  metar="PHNL 011200Z 08010KT 10SM CLR 25/15 A3000"; expect=dry ;;
  aw)   metar="PHNL 011200Z 08010KT 3SM +TSRA BKN015CB OVC030 22/20 A2990"
        # the same properties FlightGear's own launcher sets for Advanced Weather with a manual METAR
        extra=(--prop:bool:/nasal/local_weather/enabled=true --prop:bool:/sim/gui/dialogs/metar/mode/local-weather=true
               --prop:/local-weather/tmp/tile-management=METAR --prop:/local-weather/tmp/tile-type=manual) ;;
  *) echo "case is rain, dry or aw" >&2; exit 64 ;;
esac
LOG="$BH/.fgfs/wxradar-live-$CASE.log"
HOME="$BH" timeout 700 dbus-run-session -- xvfb-run -a -s "-screen 0 800x600x24" \
  bash "$REPO/launcher/src/fgfs-mga" warrior fast --airport PHNL --runway 08L \
  --addons "mga-wxradar $HERE/wxradar-live-check" -- \
  --disable-sound --timeofday=noon --disable-real-weather-fetch "--metar=$metar" --log-level=info \
  "--prop:/test/wx-expect=$expect" --geometry=640x480 \
  --prop:/sim/rendering/draw-mask/terrain=false --prop:/sim/rendering/draw-mask/models=false "${extra[@]}" \
  > "$LOG.launcher" 2>&1
rc=$?
cp "$BH/.fgfs/fgfs.log" "$LOG" 2>/dev/null
grep -h "WXCHECK" "$LOG" | sed 's/.*WXCHECK/WXCHECK/'
grep -n "Nasal runtime error\|Nasal parse error" "$LOG" | head -10
echo "fgfs-mga exit $rc; log $LOG"
grep -q "WXCHECK done pass=[0-9]* fail=0" "$LOG"
