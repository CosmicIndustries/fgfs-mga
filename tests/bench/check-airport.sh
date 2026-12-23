#!/usr/bin/env bash
# Start FlightGear on the bench at an airport through fgfs-mga, with fgfs-mga's airport data
# (world/airports/scenery) installed as the board has it, and write what FlightGear loaded
# (start position, parking spots, radios) to ~/fgbench/home/.fgfs/Export/bench/RUN-airport.xml.
#   bash tests/bench/check-airport.sh RUN [fgfs-mga words and options, e.g. --ramp=GA1]
# AIRPORT (default KEZM). No terrain for KEZM on the bench: the sim starts over a sea-level tile,
# which is enough to check the airport data. About 2 minutes.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"; BH="$BENCH/home"
RUN="${1:?usage: check-airport.sh RUN [options]}"; shift
[[ "$RUN" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "RUN may use letters, digits, . _ - only" >&2; exit 64; }
OUT="$BH/.fgfs/Export/bench"; mkdir -p "$OUT"; rm -f "$OUT/$RUN-airport.xml"
MS="$BH/.fgfs/fgfs-mga-scenery"
if [[ "${NO_AIRPORT_DATA:-0}" == 1 ]]; then rm -rf -- "$BH/.fgfs/fgfs-mga-scenery"
else mkdir -p "$MS" && cp -r "$REPO/world/airports/scenery/." "$MS/"; fi
HOME="$BH" timeout "${CHECK_TIMEOUT:-900}" dbus-run-session -- xvfb-run -a -s "-screen 0 640x480x24" \
  bash "$REPO/launcher/src/fgfs-mga" warrior "${PRESET:-fast}" --airport "${AIRPORT:-KEZM}" --addons "$HERE/addons/bench-airport" "$@" -- \
  --disable-sound --timeofday=noon --disable-real-weather-fetch --geometry=320x240 --log-level=info \
  "--prop:/sim/bench/run-name=$RUN" --prop:/sim/rendering/draw-mask/terrain=false \
  --prop:/sim/rendering/draw-mask/models=false --prop:/sim/rendering/draw-mask/clouds=false \
  > "$OUT/$RUN.launcher.txt" 2>&1
rc=$?
cp "$BH/.fgfs/fgfs.log" "$OUT/$RUN.fgfs.log" 2>/dev/null
[[ -f "$OUT/$RUN-airport.xml" ]] || { echo "no result (fgfs-mga exit $rc); see $OUT/$RUN.launcher.txt"; exit 1; }
echo "result: $OUT/$RUN-airport.xml"
