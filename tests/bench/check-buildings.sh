#!/usr/bin/env bash
# Bench check for fgfs-mga-buildings: stand-in footprints (a street of houses, a store and a tall
# building) near Honolulu, where the bench has terrain; real fgelev places them on FlightGear's ground;
# FlightGear then loads them through fgfs-mga and takes a screenshot looking at them.
#   bash tests/bench/check-buildings.sh RUN
# Writes ~/fgbench/home/.fgfs/Export/bench/RUN.* (launcher output, fgfs.log, screenshot). About 2 minutes.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"; BH="$BENCH/home"
RUN="${1:?usage: check-buildings.sh RUN}"
[[ "$RUN" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "RUN may use letters, digits, . _ - only" >&2; exit 64; }
OUT="$BH/.fgfs/Export/bench"; mkdir -p "$OUT"; rm -f "$OUT/$RUN".*
WORK="$(mktemp -d)"; trap 'rm -rf -- "$WORK"' EXIT
FGELEV="${FGELEV:-$BENCH/flightgear-2024.1.7/build/utils/fgelev/fgelev}"
ROOT="$BH/.fgfs/fgdata_2024_1"
LAT="${LAT:-21.3300}"; LON="${LON:--157.9100}"
python3 -I "$HERE/make-footprints.py" "$LAT" "$LON" > "$WORK/fp.geojsonl" || exit 1
rm -rf -- "$BH/.fgfs/fgfs-mga-scenery/Buildings"
FGELEV="$FGELEV" HOME="$BH" FG_HOME="$BH/.fgfs" FGFS_MGA_TERRASYNC="$BH/.fgfs/TerraSync" \
  python3 -I "$REPO/launcher/src/fgfs-mga-buildings" build "$LAT" "$LON" 0 --footprints "$WORK/fp.geojsonl" \
  --fg-root "$ROOT" --fg-scenery "$ROOT/Scenery" > "$OUT/$RUN.build.txt" 2>&1 || { cat "$OUT/$RUN.build.txt"; exit 1; }
cat "$OUT/$RUN.build.txt"
# look north at the street from 400 m south of it, 60 m up
VLAT="$(python3 -c "print($LAT - 0.0040)")"
HOME="$BH" timeout "${CHECK_TIMEOUT:-300}" dbus-run-session -- xvfb-run -a -s "-screen 0 800x600x24" \
  bash "$REPO/launcher/src/fgfs-mga" warrior fast --lat "$VLAT" --lon "$LON" --addons "$HERE/addons/bench-shot" -- \
  --altitude=200 --heading=0 --vc=0 --in-air --timeofday=noon --disable-sound --disable-real-weather-fetch \
  --geometry=800x600 --log-level=info --prop:/sim/bench/shot-wait-s=40 --fov=40 \
  --prop:/sim/current-view/pitch-offset-deg=-8 > "$OUT/$RUN.launcher.txt" 2>&1
rc=$?
cp "$BH/.fgfs/fgfs.log" "$OUT/$RUN.fgfs.log" 2>/dev/null
shot="$(ls -t "$OUT"/fgfs-*.png "$OUT"/*.png 2>/dev/null | head -1)"
[[ -n "$shot" ]] && mv "$shot" "$OUT/$RUN.png"
echo "fgfs-mga exit $rc"
grep -c 'Loading stg file.*fgfs-mga-scenery/Buildings' "$OUT/$RUN.fgfs.log" | sed 's/^/our Buildings STG files loaded: /'
grep -i 'Error parsing build entry\|unknown material' "$OUT/$RUN.fgfs.log" | head -3
ls -la "$OUT/$RUN.png" 2>/dev/null
