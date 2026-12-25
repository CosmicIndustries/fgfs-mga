#!/bin/bash
# Put the moon fixes into the board's SimGear and FlightGear source trees before a rebuild
# (fgfs-mga, Dec 24 2026). Safe to run twice: a fix already in place is left alone.
#   simgear-sky-moon-place.patch                 SGMoon::reposition moves the viewer in the moon's frame
#   flightgear-sky-sun-moon-distance.patch       (new) the moon's distance is no longer scaled twice
# Then rebuild: bash build.sh sg-openal fg-openal sg-aw fg-aw
# Usage: apply-moon-fix.sh [--check]     SG and FG may point at other trees.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SG=${SG:-~/builds/simgear-2024.1.7}; FG=${FG:-~/builds/flightgear-2024.1.7}
CHECK=0; [[ "${1:-}" == "--check" ]] && CHECK=1
OLD_FG=$(mktemp); trap 'rm -f "$OLD_FG"' EXIT
# the moon-distance patch as it was before this fix (commit e92339d), to take it out first
git -C "$HERE/.." show e92339d:flightgear-2024.1.7/flightgear-sky-sun-moon-distance.patch > "$OLD_FG"

step() {  # tree, patch, name
  if git -C "$1" apply -R --check "$2" 2>/dev/null; then echo "$3: already in place"; return; fi
  git -C "$1" apply --check "$2" || { echo "$3: does not apply to $1; nothing changed" >&2; exit 1; }
  if (( CHECK )); then echo "$3: would apply"; else git -C "$1" apply "$2" && echo "$3: applied"; fi
}
step "$SG" "$HERE/simgear-sky-moon-place.patch" "SimGear moon place"
if git -C "$FG" apply -R --check "$HERE/flightgear-sky-sun-moon-distance.patch" 2>/dev/null; then
  echo "FlightGear moon distance: already in place"
else
  if git -C "$FG" apply -R --check "$OLD_FG" 2>/dev/null; then
    if (( CHECK )); then echo "FlightGear moon distance: would replace the old patch"
    else git -C "$FG" apply -R "$OLD_FG" && git -C "$FG" apply "$HERE/flightgear-sky-sun-moon-distance.patch" && echo "FlightGear moon distance: old patch replaced"; fi
  else
    step "$FG" "$HERE/flightgear-sky-sun-moon-distance.patch" "FlightGear moon distance"
  fi
fi
(( CHECK )) || echo "Now rebuild: cd $HERE && bash build.sh sg-openal fg-openal sg-aw fg-aw"
