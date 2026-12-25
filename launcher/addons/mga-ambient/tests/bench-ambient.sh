#!/usr/bin/env bash
# Plays mga-ambient in FlightGear on the cloud bench and records what FlightGear sends to the sound card
# (fgfs-mga, GPL-2.0-or-later). Never on the board.
#   bash launcher/addons/mga-ambient/tests/bench-ambient.sh [RUN_NAME] [-- more fgfs-mga words]
# Needs the bench (tests/bench/setup-fg-bench.sh). The add-on is copied with test-only stand-in clips (each
# layer narrow-band noise at its own frequency, made by make_standin_clips.py), OpenAL Soft's wave writer
# takes the place of a sound card, and the ambient-probe add-on steps through outside view, cockpit view and
# off, logging each layer's level. analyze_capture.py then checks the recording against the log.
# The levels are raised 40 dB (TRIM_DB) so quiet layers stand above the aircraft's own sounds in the capture.
# "Ambient sound on" is kept between flights (autosave), so the run sets it on.
# Weather: a fixed METAR with moderate rain and 8 kt of wind, unless METAR= is set.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/../../../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"
RUN="${1:-ambient-$(date -u +%H%M%S)}"; shift || true
[[ "${1:-}" == "--" ]] && shift
[[ "$RUN" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "RUN_NAME may use letters, digits, . _ - only" >&2; exit 64; }
BH="$BENCH/home"; out="$BH/.fgfs/Export/bench"; mkdir -p "$out"
METAR="${METAR:-PHNL 240600Z 18008KT 3000 RA OVC015 18/16 Q1015}"
work="$BENCH/ambient-test/$RUN"; rm -rf -- "$work"; mkdir -p "$work"
mkdir -p "$work/mga-ambient"
( cd "$here/.." && find . -type f ! -path './tools/*' ! -path './tests/*' ! -path './Sounds/*' ! -name '*.pyc' \
    -exec install -D -m 644 {} "$work/mga-ambient/{}" \; )
python3 -I "$here/make_standin_clips.py" "$here/../sources.json" "$work/mga-ambient/Sounds" || exit 2
cat > "$work/alsoft.conf" <<CONF
[general]
drivers = wave
channels = stereo
frequency = 48000
sample-type = float32
[wave]
file = $work/capture.wav
CONF
rm -f "$BH/.fgfs/Export/ambient-probe.csv"
launcher="$repo/launcher/src/fgfs-mga"
echo "playing $RUN (about 2 minutes): METAR $METAR"
HOME="$BH" ALSOFT_CONF="$work/alsoft.conf" timeout 600 dbus-run-session -- xvfb-run -a -s "-screen 0 1024x768x24" \
  bash "$launcher" warrior fast --airport PHNL --runway 08L --addons "$work/mga-ambient $here/ambient-probe" "$@" -- \
  --timeofday=morning "--metar=$METAR" --disable-real-weather-fetch --geometry=320x240 --log-level=info \
  "--prop:/sim/ambient-probe/marker-dir=$work/mga-ambient/Sounds" "--prop:/sim/mga-ambient/trim-db=${TRIM_DB:-40}" --prop:/sim/mga-ambient/enabled=1 \
  --prop:/sim/rendering/draw-mask/terrain=false --prop:/sim/rendering/draw-mask/models=false \
  --prop:/sim/rendering/draw-mask/clouds=false --prop:/sim/rendering/draw-mask/aircraft=false \
  > "$out/$RUN.launcher.txt" 2>&1
rc=$?
cp "$BH/.fgfs/fgfs.log" "$out/$RUN.fgfs.log" 2>/dev/null
cp "$BH/.fgfs/Export/ambient-probe.csv" "$out/$RUN-levels.csv" 2>/dev/null
grep -a "ambient-probe:\|mga-ambient:" "$out/$RUN.fgfs.log" | sed 's/^ *[0-9.]* \[[A-Z]*\]:[a-z]* *//' | tail -12
echo "fgfs-mga exit $rc; capture $work/capture.wav"
errs="$(grep -a -A8 "Nasal runtime error" "$out/$RUN.fgfs.log" | grep -a "mga-ambient" | head -5)"
[[ -z "$errs" ]] || { echo "FAIL Nasal errors from the add-on:"; echo "$errs"; exit 1; }
nev="$(grep -ac "mga-ambient: \(dogs\|voices\) at" "$out/$RUN.fgfs.log")"
echo "single distant sounds played (rate raised for the test): $nev"
[[ "$nev" -ge 1 ]] || { echo "FAIL no dog or voice event played"; exit 1; }
python3 -I "$here/analyze_capture.py" "$work/capture.wav" "$out/$RUN-levels.csv" "$here/../sources.json"
