#!/bin/bash
# Put the launcher menu tidy-up and the in-flight static-lod fix into the board's FlightGear source tree before a
# rebuild (fgfs-mga, Dec 26 2026). Safe to run twice: a patch already in place is left alone.
#   flightgear-launcher-demos-sound-test.patch   Demos page and Test sound (Dec 17, needed first: the menu lists Demos)
#   flightgear-launcher-menu-tidy.patch          sidebar in groups (Fly, Activities, Setup), Career page, own icons,
#                                                MGA tools in the ... menu, Settings in "This flight" / "Sim and window"
#   flightgear-launcher-career-page.patch        the Career page itself: missions in order as cards (Done, Next,
#                                                Locked) with emblems, the plane's picture, a briefing and Fly, and
#                                                Career missions in the ... menu (career task, on top of the tidy-up;
#                                                replaces flightgear-launcher-career-page-v1.patch if that is in)
#   flightgear-static-lod-live.patch             /sim/rendering/static-lod/* changes apply in flight (ring and new tiles)
# Then rebuild FlightGear only (SimGear is untouched): bash build.sh fg-openal fg-aw
# Usage: apply-launcher-menu.sh [--check]     FG may point at another tree.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
FG=${FG:-~/builds/flightgear-2024.1.7}
CHECK=0; [[ "${1:-}" == "--check" ]] && CHECK=1
[[ -d "$FG/src/GUI" ]] || { echo "no FlightGear source tree at $FG (set FG=...)" >&2; exit 1; }
step() {  # patch, name, a file the patch adds or a word it puts in, to see it's already there: "FILE" or "FILE:WORD"
  local mark=$3 f=${3%%:*} w=""
  [[ "$mark" == *:* ]] && w=${mark#*:}
  if [[ -f "$FG/$f" ]] && { [[ -z "$w" ]] || grep -q -- "$w" "$FG/$f"; }; then echo "$2: already in place"; return; fi
  if ! git -C "$FG" apply --check "$HERE/$1"; then
    echo "$2: does not apply to $FG; stopped here, nothing more changed" >&2; exit 1
  fi
  if (( CHECK )); then echo "$2: would apply"; else git -C "$FG" apply "$HERE/$1" && echo "$2: applied"; fi
}
if (( CHECK )) && [[ ! -f "$FG/src/GUI/qml/Demos.qml" ]]; then
  # the menu patch sits on top of the Demos page, so a check can only go as far as it
  step flightgear-launcher-demos-sound-test.patch "Demos page and Test sound" src/GUI/qml/Demos.qml
  echo "Launcher menu tidy-up: checked after the Demos page is in (run without --check)"
  step flightgear-static-lod-live.patch "Static-lod in flight" src/Scenery/tilemgr.cxx:applyLodRanges
  exit 0
fi
step flightgear-launcher-demos-sound-test.patch "Demos page and Test sound" src/GUI/qml/Demos.qml
step flightgear-launcher-menu-tidy.patch "Launcher menu tidy-up" src/GUI/qml/Career.qml
# The first Career page (Dec 26, kept as flightgear-launcher-career-page-v1.patch) comes out before the current one
if grep -q requestMgaCareer "$FG/src/GUI/qml/Career.qml" 2>/dev/null && ! grep -q mga-mission- "$FG/src/GUI/qml/Career.qml"; then
  if ! git -C "$FG" apply -R --check "$HERE/flightgear-launcher-career-page-v1.patch"; then
    echo "Career page: the first version is in $FG but can't be taken out cleanly; stopped here, nothing more changed" >&2; exit 1
  fi
  if (( CHECK )); then echo "Career page: would replace the first version"
  else git -C "$FG" apply -R "$HERE/flightgear-launcher-career-page-v1.patch" && echo "Career page: first version taken out"; fi
fi
(( CHECK )) && grep -q requestMgaCareer "$FG/src/GUI/qml/Career.qml" 2>/dev/null && ! grep -q mga-mission- "$FG/src/GUI/qml/Career.qml" \
  || step flightgear-launcher-career-page.patch "Career page" src/GUI/qml/Career.qml:mga-mission-
step flightgear-static-lod-live.patch "Static-lod in flight" src/Scenery/tilemgr.cxx:applyLodRanges
(( CHECK )) || echo "Now rebuild: cd $HERE && bash build.sh fg-openal fg-aw"
