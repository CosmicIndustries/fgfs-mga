#!/bin/bash
# Puts simgear-aeonwave-buffer-once.patch into the board's SimGear 2024.1.8 tree (fgfs-mga, Dec 31 2026). Without it the
# AeonWave sound manager destroys each in-memory sound's buffer twice (Red Griffin ATC voices, Morse idents, marker
# beacons): "AeonWave Error (sound manager): aaxBufferDestroy: Invalid or NULL handle type at release buffer" after every
# voice, and a read of freed memory that could take down another sound. Safe to run again.
# Then rebuild the AeonWave build: bash build.sh sg-aw fg-aw
# Undo: git -C ~/builds/simgear-2024.1.8 apply -R <this folder>/simgear-aeonwave-buffer-once.patch, then the same rebuild.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SG=${SG:-$HOME/builds/simgear-2024.1.8}
P="$HERE/simgear-aeonwave-buffer-once.patch"
[[ -f "$SG/simgear/sound/soundmgr_aeonwave.cxx" ]] || { echo "No SimGear source tree at $SG (set SG=... to point at it)." >&2; exit 1; }
if git -C "$SG" apply --reverse --check "$P" 2>/dev/null; then
  echo "AeonWave buffer fix already in $SG."
elif git -C "$SG" apply --check "$P" 2>/dev/null; then
  git -C "$SG" apply "$P"
  echo "AeonWave buffer fix put into $SG/simgear/sound/soundmgr_aeonwave.cxx."
else
  echo "simgear-aeonwave-buffer-once.patch doesn't fit $SG/simgear/sound/soundmgr_aeonwave.cxx (changed by hand?). Nothing changed." >&2
  exit 1
fi
