#!/usr/bin/env bash
# install-cabri.sh [AIRCRAFT_DIR]: add the Guimbal Cabri G2 flight model next to the FGAddon R22 (needs R22 installed).
# Writes R22/Cabri-G2.xml and R22/Cabri-G2-set.xml only; the R22's own files are never touched.
# The two files are built fresh from the installed R22BetaII.xml by tools/make_cabri.py (python3, stdlib only).
# Undo: install-cabri.sh --undo [AIRCRAFT_DIR]   Fly: fgfs-mga cabri
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UNDO=0; [[ "${1:-}" == --undo ]] && { UNDO=1; shift; }
R22="${1:-$HOME/.fgfs/Aircraft}/R22"
BKROOT="$HOME/.fgfs/cosmic-backups"
if (( UNDO )); then
  last="$(ls -d "$BKROOT"/cabri-g2-* 2>/dev/null | sort | tail -n 1 || true)"
  for f in Cabri-G2.xml Cabri-G2-set.xml; do
    [[ -L "$R22/$f" ]] && { echo "refusing symlink: $R22/$f" >&2; exit 1; }
    if [[ -n "$last" && -f "$last/$f" ]]; then cp -p "$last/$f" "$R22/$f"; echo "restored $f"
    else rm -f -- "$R22/$f"; echo "removed $f"; fi
  done
  exit 0
fi
[[ -f "$R22/R22-set.xml" && -f "$R22/R22BetaII.xml" ]] || { echo "R22 not installed at $R22 (install it from the launcher's Aircraft page first)" >&2; exit 1; }
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
python3 "$HERE/tools/make_cabri.py" "$R22" "$T" >/dev/null
BK="$BKROOT/cabri-g2-$(date +%Y%m%d-%H%M%S)"
for f in Cabri-G2.xml Cabri-G2-set.xml; do
  [[ -L "$R22/$f" ]] && { echo "refusing symlink: $R22/$f" >&2; exit 1; }
  if [[ -f "$R22/$f" ]]; then mkdir -p "$BK"; cp -p "$R22/$f" "$BK/$f"; fi
  cp "$T/$f" "$R22/$f.tmp.$$" && mv -f "$R22/$f.tmp.$$" "$R22/$f"
done
[[ -d "$BK" ]] && echo "backup of the older Cabri files: $BK"
echo "Cabri G2 installed in $R22. Fly it: fgfs-mga cabri"
