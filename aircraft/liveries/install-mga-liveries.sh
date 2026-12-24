#!/usr/bin/env bash
# install-mga-liveries.sh [AIRCRAFT_DIR]: add the MGA Aviation N0MGA livery to the FGAddon Zlin-50lx and c182s.
# AIRCRAFT_DIR defaults to ~/.fgfs/Aircraft. Only MGA-N0MGA.* files are written; stock files are never touched.
# An older MGA-N0MGA copy is backed up first. Undo: install-mga-liveries.sh --undo [AIRCRAFT_DIR]
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UNDO=0; [[ "${1:-}" == --undo ]] && { UNDO=1; shift; }
AC="${1:-$HOME/.fgfs/Aircraft}"
STAMP="$(date +%Y%m%d-%H%M%S)"
BK="$HOME/.fgfs/livery-backups/mga-liveries-$STAMP"
FILES=("Zlin-50lx/Models/Liveries/MGA-N0MGA.xml" "Zlin-50lx/Models/Liveries/2048x2048/MGA-N0MGA.png"
       "c182s/Models/Liveries/MGA-N0MGA.xml" "c182s/Models/Liveries/MGA-N0MGA.png")
if (( UNDO )); then
  last="$(ls -d "$HOME"/.fgfs/livery-backups/mga-liveries-* 2>/dev/null | sort | tail -n 1 || true)"
  for f in "${FILES[@]}"; do
    [[ -L "$AC/$f" ]] && { echo "refusing symlink: $AC/$f" >&2; exit 1; }
    if [[ -n "$last" && -f "$last/$f" ]]; then cp -p "$last/$f" "$AC/$f"; echo "restored $f"
    elif [[ -f "$AC/$f" ]]; then rm -f -- "$AC/$f"; echo "removed $f"; fi
  done
  exit 0
fi
n=0
for plane in Zlin-50lx c182s; do
  if [[ ! -d "$AC/$plane/Models" ]]; then
    echo "skip $plane: not installed in $AC"; continue
  fi
  for f in "${FILES[@]}"; do
    [[ "$f" == "$plane/"* ]] || continue
    dst="$AC/$f"
    [[ -L "$dst" ]] && { echo "refusing symlink: $dst" >&2; exit 1; }
    mkdir -p "$(dirname "$dst")"
    if [[ -f "$dst" ]] && cmp -s "$HERE/built/$f" "$dst"; then n=$((n+1)); continue; fi   # already this one
    if [[ -f "$dst" ]]; then mkdir -p "$BK/$(dirname "$f")"; cp -p "$dst" "$BK/$f"; fi
    cp "$HERE/built/$f" "$dst.tmp.$$" && mv -f "$dst.tmp.$$" "$dst"
    n=$((n+1))
  done
  echo "installed MGA livery on $plane"
done
[[ -d "$BK" ]] && echo "backup of older MGA files: $BK"
echo "$n files written. In the sim: aircraft menu > Select Livery > MGA Aviation N0MGA (fgfs-mga picks it by itself)."
