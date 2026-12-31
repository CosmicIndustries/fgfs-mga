#!/usr/bin/env bash
# Fly one scripted traffic pattern on the cloud test bench, through the real fgfs-mga launcher
# (fgfs-mga, GPL-2.0-or-later).
#
#   bash fly-pattern.sh [RUN_NAME] [-- extra fgfs-mga words/options]
#
# Needs a bench made by setup-fg-bench.sh (BENCH, default ~/fgbench). Starts fgfs-mga with the
# Warrior (PA28-161-160) on a virtual X display, loads the bench-pattern add-on, which starts the
# engine the normal way and flies takeoff, crosswind, downwind, base, final, landing and rollout,
# then quits. Results: $BENCH/home/.fgfs/Export/bench/RUN.csv (one row per frame),
# RUN-summary.xml, RUN.fgfs.log, and RUN-plot.png (matplotlib from $BENCH/venv).
# Exit 0 only when the pattern was completed.
#
# Environment: AIRPORT (PHNL), RUNWAY (08L), AIRCRAFT (warrior), FLIGHT_TIMEOUT (1500 s),
#   DRAW=1 to draw the scene (about 3 fps instead of about 100: only for screenshots).
# Any --prop:/sim/bench/NAME=VALUE after -- changes a pattern setting (see bench-pattern/addon-main.nas).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"
RUN="${1:-pattern-$(date -u +%Y%m%d-%H%M%S)}"; shift || true
[[ "${1:-}" == "--" ]] && shift
[[ "$RUN" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "RUN_NAME may use letters, digits, . _ - only" >&2; exit 64; }
AIRPORT="${AIRPORT:-PHNL}"; RUNWAY="${RUNWAY:-08L}"; AIRCRAFT="${AIRCRAFT:-warrior}"
BH="$BENCH/home"
# the launcher under test: FGFS_MGA, else this checkout's (tests/bench/), else the bench's copy
LAUNCHER="${FGFS_MGA:-}"
if [[ -z "$LAUNCHER" && -f "$HERE/../../launcher/src/fgfs-mga" ]]; then LAUNCHER="$(cd "$HERE/../.." && pwd)/launcher/src/fgfs-mga"; fi
LAUNCHER="${LAUNCHER:-$BENCH/fgfs-mga/launcher/src/fgfs-mga}"
ADDON="$HERE/addons/bench-pattern"
OUT="$BH/.fgfs/Export/bench"
for f in "$LAUNCHER" "$BH/builds/flightgear-${FG_TAG:-2024.1.7}/build/src/Main/fgfs" "$BH/.fgfs/fgdata_2024_1/version"; do
  [[ -e "$f" ]] || { echo "missing $f: run setup-fg-bench.sh first" >&2; exit 2; }
done
for t in xvfb-run dbus-run-session; do command -v "$t" >/dev/null || { echo "missing $t" >&2; exit 2; }; done
mkdir -p "$OUT"
rm -f "$OUT/$RUN.csv" "$OUT/$RUN-summary.xml"

draw=()
if [[ "${DRAW:-0}" != 1 ]]; then
  # Rendering only: the scene is loaded and the FDM sees the same ground, it just isn't drawn.
  draw=(--prop:/sim/rendering/draw-mask/terrain=false --prop:/sim/rendering/draw-mask/models=false
        --prop:/sim/rendering/draw-mask/clouds=false --prop:/sim/rendering/draw-mask/aircraft=false)
fi
echo "flying $RUN: $AIRCRAFT at $AIRPORT runway $RUNWAY (about 7 minutes)"
# a --timeofday= or --start-date-... among the extra words replaces the bench's noon (fgfs would let noon win)
tod="--timeofday=noon"; for w in "$@"; do [[ "$w" == --timeofday=* || "$w" == --start-date-* ]] && tod=""; done
HOME="$BH" timeout "${FLIGHT_TIMEOUT:-1500}" dbus-run-session -- xvfb-run -a -s "-screen 0 1024x768x24" \
  bash "$LAUNCHER" "$AIRCRAFT" fast --airport "$AIRPORT" --runway "$RUNWAY" --addons "$ADDON" "$@" -- \
  --disable-sound $tod --wind=0@0 --disable-real-weather-fetch --geometry=320x240 \
  --log-level=info "--prop:/sim/bench/run-name=$RUN" "${draw[@]}" > "$OUT/$RUN.launcher.txt" 2>&1
rc=$?
cp "$BH/.fgfs/fgfs.log" "$OUT/$RUN.fgfs.log" 2>/dev/null
result="$(sed -n 's:.*<result[^>]*>\(.*\)</result>.*:\1:p' "$OUT/$RUN-summary.xml" 2>/dev/null)"
grep "bench-pattern:" "$OUT/$RUN.fgfs.log" 2>/dev/null | sed 's/.*bench-pattern: /  /'
PY="${PLOT_PYTHON:-$BENCH/venv/bin/python}"; [[ -x "$PY" ]] || PY=python3
if [[ -f "$OUT/$RUN.csv" ]] && "$PY" -c 'import matplotlib' 2>/dev/null; then
  "$PY" -I "$HERE/plot-pattern.py" "$OUT/$RUN.csv" "$OUT/$RUN-plot.png" && echo "plot: $OUT/$RUN-plot.png"
fi
echo "result: ${result:-none} (fgfs-mga exit $rc); files in $OUT"
[[ "$result" == pattern-complete ]]
