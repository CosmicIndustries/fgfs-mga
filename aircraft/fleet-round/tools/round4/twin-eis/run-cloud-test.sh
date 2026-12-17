#!/usr/bin/env bash
# Cloud (not board) runtime check of the Seminole G1000 NXi two-engine strip, 2026-12-17.
# Ubuntu 24.04: sudo apt-get install flightgear xvfb dbus imagemagick   (FlightGear 2020.3.18, its own fgdata)
# AIRCRAFT_DIR must hold SenecaII (FGAddon; github.com/FGMEMBERS/SenecaII branch fgaddon was used) with
# aircraft/fleet-round/built/SenecaII copied over it.
# Usage: run-cloud-test.sh AIRCRAFT_DIR OUT_DIR [gui]
#   gui: opens the MFD in a window at full size; otherwise looks at the panel from the pilot's seat.
# The test add-on starts both engines, cuts the right mixture and logs TWINCHECK lines; screenshots are taken
# from the X display (FlightGear's own screen-capture does not write under Xvfb).
set -euo pipefail
AIRCRAFT_DIR=$(realpath "$1"); OUT=$(realpath -m "$2"); MODE=${3:-panel}
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT/home"
pgrep -f "Xvfb :99" >/dev/null || { Xvfb :99 -screen 0 1280x960x24 >/dev/null 2>&1 & sleep 3; }
EXTRA=(); [[ $MODE == gui ]] && EXTRA=(--prop:/test/gui=1)
FG_HOME="$OUT/home" DISPLAY=:99 timeout 200 dbus-run-session /usr/games/fgfs \
  --fg-root=/usr/share/games/flightgear --fg-aircraft="$AIRCRAFT_DIR" --aircraft=PA44-180-nxi \
  --airport=PHNL --runway=08L --disable-sound --disable-real-weather-fetch --disable-ai-traffic \
  --timeofday=noon --geometry=1280x960 --disable-splash-screen --disable-terrasync \
  --addon="$HERE/twin-eis-check" "${EXTRA[@]}" > "$OUT/fg.log" 2>&1 &
for i in $(seq 1 40); do sleep 5; grep -q "shot both engines" "$OUT/fg.log" && break; done
import -display :99 -window root "$OUT/both-engines-$MODE.png"
for i in $(seq 1 30); do sleep 5; grep -q "TWINCHECK done" "$OUT/fg.log" && break; done
import -display :99 -window root "$OUT/right-engine-cut-$MODE.png"
pkill -f "/usr/games/fgfs" || true
grep -E "TWINCHECK|Cosmic glass" "$OUT/fg.log"
