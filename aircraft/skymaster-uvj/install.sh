#!/bin/bash
# Install the Skymaster UVJ beside the stock Cessna337 package.
#   bash install.sh            build from the stock package and copy the new files in
#   bash install.sh --undo     remove only the files this script added
# Only new file names are written (Cessna337-UVJ-*, Models/Cessna337-UVJ.xml,
# Models/Cessna337_Skymaster-UVJ.ac, Systems/uvjoint.xml). An existing file is never
# overwritten: it is moved to a dated backup first. Needs no sudo.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
AC="${FG_CESSNA337_DIR:-$HOME/.fgfs/Aircraft/Cessna337}"
LIST="$AC/.uvj-installed-files"
FILES="Cessna337-UVJ-set.xml Cessna337-UVJ-JSBSim.xml Systems/uvjoint.xml Models/Cessna337-UVJ.xml Models/Cessna337_Skymaster-UVJ.ac"

if [ ! -f "$AC/Cessna337-set.xml" ]; then
  echo "Stock Cessna337 not found at $AC. Install it from the launcher's Aircraft page first," >&2
  echo "or set FG_CESSNA337_DIR." >&2
  exit 1
fi

if [ "${1:-}" = "--undo" ]; then
  [ -f "$LIST" ] || { echo "nothing to undo"; exit 0; }
  while read -r f; do rm -fv "$AC/$f"; done < "$LIST"
  rm -f "$LIST"; exit 0
fi

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
python3 "$HERE/src/build_uvj.py" "$AC" "$TMP"
BK="$HOME/.fgfs/backups/skymaster-uvj-$(date +%Y%m%d-%H%M%S)"
: > "$LIST.new"
for f in $FILES; do
  if [ -e "$AC/$f" ]; then mkdir -p "$BK/$(dirname "$f")"; mv "$AC/$f" "$BK/$f"; echo "backed up $f -> $BK"; fi
  mkdir -p "$AC/$(dirname "$f")"; cp "$TMP/$f" "$AC/$f"; echo "installed $AC/$f"; echo "$f" >> "$LIST.new"
done
mv "$LIST.new" "$LIST"
echo "Fly it with:  fgfs-mga Cessna337-UVJ"
