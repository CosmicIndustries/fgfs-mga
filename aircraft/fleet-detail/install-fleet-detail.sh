#!/usr/bin/env bash
# install-fleet-detail.sh [--png] [AIRCRAFT_DIR]: worn, mipmapped wear maps on MGA's FlightGear fleet.
#
# For each aircraft folder that is installed (PA28: Warrior, Archer, Arrow; SenecaII: Seminole; R22: Cabri G2)
# this writes Models/Detail/ (wear and normal maps, effects, models.txt) and Models/<model>-detail.xml
# wrappers. Stock files are never changed. fgfs-mga then flies the -detail model by itself (--no-detail: plain).
#
#   - The baked PNGs become DXT .dds files with a full mip chain (ImageMagick `convert`): DXT1 for the plain
#     dirt masks, DXT5 for normal maps (alpha = specular mask) and for masks that carry a reflection map.
#     DDS rows run top-down in FlightGear, so the images are flipped on the way in. --png, or no ImageMagick:
#     the PNGs are used as they are and FlightGear makes the mipmaps itself.
#   - A wrapper is only written when the model it includes is there (e.g. the Archer's PA28-181-MGA.xml comes
#     from aircraft/fleet-round).
#
# AIRCRAFT_DIR defaults to ~/.fgfs/Aircraft. Older copies of these files are backed up first.
# Undo: install-fleet-detail.sh --undo [AIRCRAFT_DIR] puts back what the last install replaced and removes the
# rest; run it again to go back one more install.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UNDO=0; PNG=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --undo) UNDO=1 ;;
    --png)  PNG=1 ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) break ;;
  esac
  shift
done
AC="${1:-$HOME/.fgfs/Aircraft}"
BKROOT="$HOME/.fgfs/livery-backups"
STAMP="$(date +%Y%m%d-%H%M%S-%N)"
BK="$BKROOT/fleet-detail-$STAMP"
PLANES=(PA28 SenecaII R22)

# every file this package can write, relative to AIRCRAFT_DIR
all_files() {
  local plane f
  for plane in "${PLANES[@]}"; do
    (cd "$HERE/built" && find "$plane" -type f | sort) | while read -r f; do
      echo "$f"
      if [[ "$f" == *.png && "$f" == */Detail/* ]]; then echo "${f%.png}.dds"; fi
    done
  done
  return 0
}

if (( UNDO )); then
  last="$(ls -d "$BKROOT"/fleet-detail-* 2>/dev/null | grep -v '\.undone$' | sort | tail -n 1 || true)"
  all_files | while read -r f; do
    [[ -L "$AC/$f" ]] && { echo "refusing symlink: $AC/$f" >&2; exit 1; }
    if [[ -n "$last" && -f "$last/$f" ]]; then cp -p "$last/$f" "$AC/$f"; echo "restored $f"
    elif [[ -f "$AC/$f" ]]; then rm -f -- "$AC/$f"; echo "removed $f"; fi
  done
  for plane in "${PLANES[@]}"; do
    rm -f -- "$AC/$plane/Models/Detail/.dds-sources"; rmdir "$AC/$plane/Models/Detail" 2>/dev/null || true
  done
  # that backup is used up; the next --undo goes one install further back
  [[ -n "$last" ]] && mv -- "$last" "$last.undone"
  exit 0
fi

CONVERT=""
if (( ! PNG )) && command -v convert >/dev/null 2>&1; then CONVERT=convert; fi

put() {  # put SRC DST : write DST from SRC atomically, backing up an older DST (nothing when it is the same)
  local src="$1" dst="$2" rel="${2#"$AC"/}"
  [[ -L "$dst" ]] && { echo "refusing symlink: $dst" >&2; exit 1; }
  if [[ -f "$dst" ]] && cmp -s "$src" "$dst"; then same=$((same+1)); return 0; fi
  mkdir -p "$(dirname "$dst")"
  if [[ -f "$dst" ]]; then mkdir -p "$BK/$(dirname "$rel")"; cp -p "$dst" "$BK/$rel"; fi
  cp "$src" "$dst.tmp.$$" && chmod 644 "$dst.tmp.$$" && mv -f "$dst.tmp.$$" "$dst"
  written=$((written+1))
}

to_dds() {  # to_dds PNG DDS : flipped DXT with every mip level
  local png="$1" dds="$2" comp=dxt1 tmp
  [[ "$(identify -format '%[channels]' "$png" 2>/dev/null)" == *a* ]] && comp=dxt5
  tmp="$(mktemp "${TMPDIR:-/tmp}/fleet-detail.XXXXXX")"
  if nice -n 10 convert "$png" -flip -define dds:compression=$comp \
       -define dds:mipmaps=12 "DDS:$tmp" 2>/dev/null && [[ -s "$tmp" ]]; then
    put "$tmp" "$dds"; rm -f -- "$tmp"; return 0
  fi
  rm -f -- "$tmp"; return 1
}

total=0; same=0; kept=0; written=0
for plane in "${PLANES[@]}"; do
  if [[ ! -d "$AC/$plane/Models" ]]; then echo "skip $plane: not installed in $AC"; continue; fi
  use_png=0
  # Which PNG each installed .dds was made from (sha256), so an Update only converts the ones that changed.
  srcs="$AC/$plane/Models/Detail/.dds-sources"; newsrcs="$(mktemp "${TMPDIR:-/tmp}/fleet-detail.XXXXXX")"
  # textures first: a .dds per baked PNG (or the PNG itself)
  while read -r rel; do
    h="$(sha256sum "$HERE/built/$rel" | cut -d' ' -f1)"
    if [[ -n "$CONVERT" && -s "$AC/${rel%.png}.dds" && -f "$srcs" ]] && grep -qxF "$h $rel" "$srcs"; then
      kept=$((kept+1)); echo "$h $rel" >> "$newsrcs"
    elif [[ -n "$CONVERT" ]] && to_dds "$HERE/built/$rel" "$AC/${rel%.png}.dds"; then
      echo "$h $rel" >> "$newsrcs"
    else use_png=1; fi
    put "$HERE/built/$rel" "$AC/$rel"
    total=$((total+1))
  done < <(cd "$HERE/built" && find "$plane/Models/Detail" -name '*.png' | sort)
  # effects (pointing at .png when any texture could not be made into a .dds)
  while read -r rel; do
    if (( use_png )) && [[ "$rel" == *.eff ]]; then
      tmp="$(mktemp "${TMPDIR:-/tmp}/fleet-detail.XXXXXX")"
      sed 's/\.dds</.png</' "$HERE/built/$rel" > "$tmp"; put "$tmp" "$AC/$rel"; rm -f -- "$tmp"
    else
      put "$HERE/built/$rel" "$AC/$rel"
    fi
    total=$((total+1))
  done < <(cd "$HERE/built" && find "$plane/Models/Detail" -name '*.eff' | sort)
  # wrappers, only where the model they include exists; models.txt keeps only those
  keep="$(mktemp "${TMPDIR:-/tmp}/fleet-detail.XXXXXX")"
  echo "# aircraft id -> model with fleet detail (fgfs-mga reads this)" > "$keep"
  while read -r id path; do
    [[ -z "$id" || "$id" == \#* ]] && continue
    w="$plane/Models/${path##*/}"
    base="$(sed -n 's/.*<PropertyList include="\([^"]*\)".*/\1/p' "$HERE/built/$w")"
    if [[ -f "$AC/$plane/Models/$base" ]]; then
      put "$HERE/built/$w" "$AC/$w"; echo "$id $path" >> "$keep"; total=$((total+1))
    fi
  done < "$HERE/built/$plane/Models/Detail/models.txt"
  put "$keep" "$AC/$plane/Models/Detail/models.txt"; rm -f -- "$keep"
  mv -f -- "$newsrcs" "$srcs"; chmod 644 "$srcs"
  kind="DDS with mipmaps"; (( use_png )) && kind="PNG (FlightGear makes the mipmaps)"
  echo "fleet detail on $plane: $(grep -vc '^#' "$AC/$plane/Models/Detail/models.txt") models, textures as $kind"
done
[[ -d "$BK" ]] && echo "backup of older fleet-detail files: $BK"
echo "$total files in place: $written written, $same already the same; $kept textures already made from the same image (not converted again). fgfs-mga flies the worn models by itself; --no-detail for the plain ones."
