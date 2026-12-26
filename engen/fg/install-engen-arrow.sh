#!/bin/bash
# Put EnGen engine sound into the PA-28R Arrow, as an extra sound file next to its normal one.
#   bash install-engen-arrow.sh          render the 16 EnGen loops into PA28/Sounds/engen/ and write
#                                        PA28/PA28R-201-engen-sound.xml from the Arrow's current sound file
#   bash install-engen-arrow.sh --undo   remove both again
# Adds files only; the Arrow's own sound file and -set.xml are not changed. Needs python3 with numpy
# (not scipy: the genome is already made, from the IO-360 cruise recording in aircraft/real-sounds).
# Fly it with: fgfs-mga arrow --engen
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
AC="${FG_AIRCRAFT_DIR:-$HOME/.fgfs/Aircraft}"
PA28="$AC/PA28"
LOOPS="$PA28/Sounds/engen"
OUT="$PA28/PA28R-201-engen-sound.xml"
GENOME="$HERE/genomes/io360-cruise.json"

if [[ "${1:-}" == "--undo" ]]; then
  rm -f "$OUT"
  if [[ -d "$LOOPS" ]]; then rm -f "$LOOPS"/engen-*.wav "$LOOPS/loops.txt"; rmdir "$LOOPS" 2>/dev/null || true; fi
  echo "EnGen removed from the Arrow"
  exit 0
fi

[[ -f "$PA28/PA28R-201-sound.xml" ]] || {
  echo "no $PA28/PA28R-201-sound.xml: install the real engine sounds first (Board window > Update)" >&2; exit 1; }
# make_fg_pack.py only reads and writes under the home and temp folders, and the repo may sit elsewhere
TMPG="$(mktemp --suffix=.json)"; trap 'rm -f "$TMPG"' EXIT
cp "$GENOME" "$TMPG"
python3 "$HERE/make_fg_pack.py" loops "$TMPG" "$LOOPS" >/dev/null
python3 "$HERE/make_fg_pack.py" xml "$PA28/PA28R-201-sound.xml" "$OUT" Aircraft/PA28/Sounds/engen "$LOOPS" --engine 0
echo "EnGen is in the Arrow. Fly it with:"
echo "  fgfs-mga arrow --engen"
