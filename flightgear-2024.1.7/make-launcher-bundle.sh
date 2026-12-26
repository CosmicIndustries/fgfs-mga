#!/bin/bash
# Rebuilds flightgear-launcher-mga-gui.patch (what apply-launcher-menu.sh puts in) from a FlightGear 2024.1.7 git tree
# that has the whole patch stack committed, e.g. the cloud bench's tree after a package adds its patch:
#   bash make-launcher-bundle.sh ~/fgbench/flightgear-2024.1.7
# The bundle is every change to src/GUI and the tile manager from plain 2024.1.7 to that tree's HEAD.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
T=${1:?usage: make-launcher-bundle.sh FLIGHTGEAR_GIT_TREE}
BASE=7241807173248abd838e2ab11337fbc5b2ae20b0
[[ -z "$(git -C "$T" status --porcelain -- src/GUI src/Scenery)" ]] || { echo "commit the changes in $T first" >&2; exit 1; }
git -C "$T" diff --binary --full-index "$BASE" HEAD -- src/GUI src/Scenery/tilemgr.cxx src/Scenery/tilemgr.hxx \
  > "$HERE/flightgear-launcher-mga-gui.patch"
echo "wrote $HERE/flightgear-launcher-mga-gui.patch ($(grep -c '^diff --git' "$HERE/flightgear-launcher-mga-gui.patch") files) from $(git -C "$T" rev-parse --short HEAD)"
