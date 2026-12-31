#!/bin/bash
# Puts fgfs-mga's launcher window into the board's FlightGear 2024.1.7 source tree before a rebuild, whatever state
# that tree is in (fgfs-mga, Dec 26 2026). One file carries it: flightgear-launcher-mga-gui.patch, every change to
# src/GUI (and the tile manager's static-lod fix) measured from plain FlightGear 2024.1.7. Built from the patches
# beside it, in this order (each is kept for reading; make-launcher-bundle.sh rebuilds the bundle):
#   flightgear-mga-on-2024.1.7.patch + new-files    the MGA launcher pages the board already has (Training, ...)
#   flightgear-launcher-carrier-search.patch        carrier search on the Location page
#   flightgear-launcher-demos-sound-test.patch      Demos page and Test sound
#   flightgear-launcher-menu-tidy.patch             sidebar groups, Career page, own icons, Settings order
#   flightgear-launcher-career-page.patch           the Career page: missions in order, briefing and Fly, artwork
#                                                   (its first version, -v1, is recognised and replaced)
#   flightgear-launcher-menu-bar.patch              menu bar with drop-downs, launcher art, extra tools list
#   flightgear-launcher-engen-sound.patch           Settings > Sound: Engine sound (Plane's own / EnGen, like --engen)
#   flightgear-static-lod-live.patch                static-lod changes apply in flight
#   flightgear-launcher-addon-dedupe.patch          each add-on listed and loaded once (Dec 29 fix, f52da68)
# For each file it rebuilds every stage of that list from plain 2024.1.7 (read from the tree's own git history) and
# compares your file with them. Already the newest: left alone. Exactly an earlier stage (a patch not put in yet):
# replaced with the newest. Changed by hand: your edits are merged in where they don't touch the same lines; where
# they do, the newest file wins and your copy stays in the backup folder, named in the summary.
# Before anything is written, every file it will change is copied to
#   ~/builds/fg-2024.1.7/launcher-backups/<date-time>/  with restore.sh  (bash restore.sh puts them all back)
# Safe to run again: a second run finds everything in place.
# Usage: apply-launcher-menu.sh [--check]   (--check says what it would do and writes nothing). FG=... for another tree.
# Then rebuild FlightGear only (SimGear is untouched): bash build.sh fg-openal fg-aw
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
FG=${FG:-$HOME/builds/flightgear-2024.1.7}
BUNDLE="$HERE/flightgear-launcher-mga-gui.patch"
BASE=7241807173248abd838e2ab11337fbc5b2ae20b0     # FlightGear tag 2024.1.7 (UPSTREAM.txt)
BACKUPS=${BACKUPS:-$HOME/builds/fg-2024.1.7/launcher-backups}
CHECK=0; [[ "${1:-}" == "--check" ]] && CHECK=1

[[ -d "$FG/src/GUI" ]] || { echo "No FlightGear source tree at $FG (set FG=... to point at it)." >&2; exit 1; }
[[ -f "$BUNDLE" ]] || { echo "Missing $BUNDLE: pull the repo first (git pull --ff-only)." >&2; exit 1; }
if ! git -C "$FG" cat-file -e "$BASE^{commit}" 2>/dev/null; then
  echo "$FG has no FlightGear 2024.1.7 history (commit ${BASE:0:12}), so plain 2024.1.7 files can't be read from it." >&2
  echo "Nothing changed. If the tree was copied without .git, run prep.sh for a fresh 2024.1.7 checkout." >&2
  exit 1
fi

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mapfile -t FILES < <(sed -n 's|^diff --git a/\(.*\) b/.*|\1|p' "$BUNDLE")
mkdir -p "$TMP/base"
for f in "${FILES[@]}"; do
  if git -C "$FG" cat-file -e "$BASE:$f" 2>/dev/null; then
    mkdir -p "$TMP/base/$(dirname "$f")"; git -C "$FG" show "$BASE:$f" > "$TMP/base/$f"
  fi
done
# The repo's stages, each a full set of these files: plain 2024.1.7, then each patch on top in the order the board got
# them. A file in your tree that matches one stage exactly has no hand edits; otherwise the closest stage is the base
# for a three-way merge, so only your own edits count as yours.
INC=(--include='src/GUI/*' --include='src/Scenery/tilemgr.*')
STAGES=(base)
stage() {  # name, previous stage, then what to add: patch files, or "tgz:FILE"
  local name=$1 prev=$2 x; shift 2
  cp -a "$TMP/$prev" "$TMP/$name"
  for x in "$@"; do
    if [[ "$x" == tgz:* ]]; then tar -xzf "$HERE/${x#tgz:}" -C "$TMP/$name"
    else (cd "$TMP/$name" && git apply --whitespace=nowarn "${INC[@]}" "$HERE/$x") || return 1; fi
  done
  STAGES+=("$name")
}
stage s1 base flightgear-mga-on-2024.1.7.patch tgz:flightgear-new-files.tgz \
 && stage s2 s1 flightgear-launcher-carrier-search.patch \
 && stage s3 s2 flightgear-launcher-demos-sound-test.patch \
 && stage s4 s3 flightgear-launcher-menu-tidy.patch flightgear-static-lod-live.patch \
 && stage s5v1 s4 flightgear-launcher-career-page-v1.patch \
 && stage s5 s4 flightgear-launcher-career-page.patch \
 && stage s6 s5 flightgear-launcher-menu-bar.patch \
 && stage s7 s6 flightgear-launcher-engen-sound.patch \
 && stage new s7 flightgear-launcher-addon-dedupe.patch \
 || { echo "The repo's launcher patches don't stack on plain FlightGear 2024.1.7 (a repo problem, not your tree). Nothing changed." >&2; exit 1; }
mkdir -p "$TMP/bundle"; cp -a "$TMP/base/." "$TMP/bundle/"
(cd "$TMP/bundle" && git apply --whitespace=nowarn "$BUNDLE") && diff -r -q "$TMP/bundle" "$TMP/new" >/dev/null \
  || { echo "flightgear-launcher-mga-gui.patch doesn't match the patches beside it (run make-launcher-bundle.sh). Nothing changed." >&2; exit 1; }

declare -a ACT=() SRC=()
same=0; copy=0; merged=0; replaced=0
for f in "${FILES[@]}"; do
  new="$TMP/new/$f"; ours="$FG/$f"
  [[ -f "$new" ]] || continue
  if [[ -f "$ours" ]] && cmp -s "$ours" "$new"; then same=$((same+1)); continue; fi
  if [[ ! -f "$ours" ]]; then ACT+=("$f"); SRC+=("$new"); copy=$((copy+1)); continue; fi
  best=""; bestn=999999999
  for st in "${STAGES[@]}"; do
    [[ -f "$TMP/$st/$f" ]] || continue
    if cmp -s "$ours" "$TMP/$st/$f"; then best=$st; bestn=0; break; fi
    n=$( { diff "$ours" "$TMP/$st/$f" || true; } | wc -l)
    (( n < bestn )) && { best=$st; bestn=$n; }
  done
  if [[ -z "$best" ]] || (( bestn == 0 )); then   # an earlier stage exactly, or a file only MGA has: put the tested one in
    ACT+=("$f"); SRC+=("$new"); copy=$((copy+1)); continue
  fi
  mkdir -p "$TMP/merged/$(dirname "$f")"
  if git merge-file -q -p "$ours" "$TMP/$best/$f" "$new" > "$TMP/merged/$f" 2>/dev/null; then
    if cmp -s "$TMP/merged/$f" "$ours"; then same=$((same+1)); continue; fi   # the newest version plus your edits already
    ACT+=("$f"); SRC+=("$TMP/merged/$f"); merged=$((merged+1))
    echo "kept your own edits in $f (merged)"
  else
    ACT+=("$f"); SRC+=("$new"); replaced=$((replaced+1))
    echo "NOTE: your own edits in $f touch the same lines as the new version; the new version goes in, yours stays in the backup"
  fi
done

echo "Launcher files: ${#FILES[@]} in the bundle, $same already in place, $copy to put in, $merged merged with your edits, $replaced replaced."
if (( ${#ACT[@]} == 0 )); then echo "Everything is already in place. Rebuild if you haven't since: cd $HERE && bash build.sh fg-openal fg-aw"; exit 0; fi
if (( CHECK )); then printf '  would change %s\n' "${ACT[@]}"; echo "(--check: nothing written)"; exit 0; fi

BK="$BACKUPS/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK/files"
: > "$BK/new-files.txt"
for f in "${ACT[@]}"; do
  if [[ -f "$FG/$f" ]]; then mkdir -p "$BK/files/$(dirname "$f")"; cp -p "$FG/$f" "$BK/files/$f"; else echo "$f" >> "$BK/new-files.txt"; fi
done
cat > "$BK/restore.sh" <<EOF
#!/bin/bash
# Puts back the FlightGear launcher files as they were before apply-launcher-menu.sh ran on $(date '+%F %T').
set -e
cp -a "$BK/files/." "$FG/"
while read -r f; do [[ -n "\$f" ]] && rm -f "$FG/\$f"; done < "$BK/new-files.txt"
echo "Restored. Rebuild: bash $HERE/build.sh fg-openal fg-aw"
EOF
chmod +x "$BK/restore.sh"
for i in "${!ACT[@]}"; do
  mkdir -p "$FG/$(dirname "${ACT[$i]}")"; cp "${SRC[$i]}" "$FG/${ACT[$i]}"
done
echo "Done. Backup and undo: $BK (bash $BK/restore.sh)"
echo "Now rebuild: cd $HERE && bash build.sh fg-openal fg-aw"
