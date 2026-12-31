#!/bin/bash
# Puts flightgear-addon-once.patch into the board's FlightGear 2024.1.8 tree (fgfs-mga, Dec 31 2026). With it, the same
# add-on folder given twice (the launcher's add-on list and the Fuel & payload page both add mga-launcher-extras) is
# loaded once instead of stopping FlightGear with "Unable to register an add-on". Safe to run again.
# Then rebuild FlightGear only: bash build.sh fg-openal fg-aw
# Undo: git -C ~/builds/flightgear-2024.1.8 apply -R <this folder>/flightgear-addon-once.patch, then the same rebuild.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
FG=${FG:-$HOME/builds/flightgear-2024.1.8}
P="$HERE/flightgear-addon-once.patch"
[[ -f "$FG/src/Main/options.cxx" ]] || { echo "No FlightGear source tree at $FG (set FG=... to point at it)." >&2; exit 1; }
if git -C "$FG" apply --reverse --check "$P" 2>/dev/null; then
  echo "Add-on fix already in $FG."
elif git -C "$FG" apply --check "$P" 2>/dev/null; then
  git -C "$FG" apply "$P"
  echo "Add-on fix put into $FG/src/Main/options.cxx."
else
  echo "flightgear-addon-once.patch doesn't fit $FG/src/Main/options.cxx (changed by hand?). Nothing changed." >&2
  exit 1
fi
