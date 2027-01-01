#!/usr/bin/env bash
# Replay Red Griffin ATC radio calls at an airport on the cloud bench, through fgfs-mga, with
# fgfs-mga's airport data installed as on the board, and record every pilot and ATC line to
# ~/fgbench/home/.fgfs/Export/bench/RUN-rgatc.xml (and "bench-rgatc:" lines in RUN.fgfs.log).
#   STEPS="t20:124.55:approach;t50:124.55:insight" bash tests/bench/check-rgatc.sh RUN [fgfs-mga words]
# Red Griffin ATC must be in ~/fgbench/home/.fgfs/Addons/RedGriffinATC (the board's copy, 2.3.0).
# The aircraft is held in the air at HOLD (lat,lon,alt_ft,heading,kt; default 3 nm north of KEZM at
# 1,300 ft heading 200), so no terrain is needed. About 3 minutes.
# EXTRA_ADDONS: more add-ons by name or full path (e.g. launcher/addons/mga-tower-hours);
# TOD: the time option (default --timeofday=noon; e.g. --start-date-lat=2027:01:06:12:00:00).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"; BH="$BENCH/home"
RUN="${1:?usage: check-rgatc.sh RUN [options]}"; shift
[[ "$RUN" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "RUN may use letters, digits, . _ - only" >&2; exit 64; }
[[ -f "$BH/.fgfs/Addons/RedGriffinATC/rgatc.nas" ]] || { echo "Red Griffin ATC is not in $BH/.fgfs/Addons" >&2; exit 2; }
OUT="$BH/.fgfs/Export/bench"; mkdir -p "$OUT"; rm -f "$OUT/$RUN-rgatc.xml"
MS="$BH/.fgfs/fgfs-mga-scenery"
mkdir -p "$MS" && cp -r "$REPO/world/airports/scenery/." "$MS/"
HOLD="${HOLD:-32.2600,-83.1400,1300,200,90}"
HOME="$BH" timeout "${CHECK_TIMEOUT:-900}" dbus-run-session -- xvfb-run -a -s "-screen 0 640x480x24" \
  bash "$REPO/launcher/src/fgfs-mga" "${AIRCRAFT:-warrior}" "${PRESET:-fast}" --airport "${AIRPORT:-KEZM}" \
  --addons "RedGriffinATC ${EXTRA_ADDONS:-} $HERE/addons/bench-rgatc" "$@" -- \
  --disable-sound ${TOD:---timeofday=noon} --disable-real-weather-fetch --geometry=320x240 --log-level=info \
  --in-air --altitude=1300 --vc=90 "--prop:/sim/bench/run-name=$RUN" "--prop:/sim/bench/rg-steps=${STEPS:?set STEPS}" \
  "--prop:/sim/bench/rg-hold=$HOLD" "--prop:/sim/bench/rg-quit-after=${QUIT_AFTER:-120}" \
  --prop:/sim/rendering/draw-mask/terrain=false --prop:/sim/rendering/draw-mask/models=false \
  --prop:/sim/rendering/draw-mask/clouds=false > "$OUT/$RUN.launcher.txt" 2>&1
rc=$?
cp "$BH/.fgfs/fgfs.log" "$OUT/$RUN.fgfs.log" 2>/dev/null
grep -E "bench-rgatc:|mga-tower-hours:" "$OUT/$RUN.fgfs.log" 2>/dev/null | sed -E 's/.*(bench-rgatc|mga-tower-hours): /  \1: /'
[[ -f "$OUT/$RUN-rgatc.xml" ]] || { echo "no result (fgfs-mga exit $rc); see $OUT/$RUN.launcher.txt"; exit 1; }
echo "result: $OUT/$RUN-rgatc.xml"
