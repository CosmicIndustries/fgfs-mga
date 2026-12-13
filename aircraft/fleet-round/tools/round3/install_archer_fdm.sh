#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "\${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../../../.." && pwd)"
SOURCE="$REPO_ROOT/aircraft/fleet-round/built/PA28"
DEST="\${PA28_DIR:-$HOME/.fgfs/Aircraft/PA28}"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$DEST/.mga-backups/archer-fdm-$STAMP"

if pgrep -x fgfs >/dev/null 2>&1; then
  echo "Close FlightGear before installing the Archer FDM override." >&2
  exit 1
fi

required_source=(
  "PA28-181-MGA.xml"
  "PA28-181-MGA-set.xml"
  "PA28-181-MGA-trainer-set.xml"
  "Systems/pa28-fcs-mga.xml"
)
for rel in "\${required_source[@]}"; do
  if [[ ! -f "$SOURCE/$rel" ]]; then
    echo "Missing repository file: $SOURCE/$rel" >&2
    exit 1
  fi
done

required_base=(
  "Systems/pa28-aerodynamics.xml"
  "Systems/pa28-metrics.xml"
  "Systems/pa28-mass-balance.xml"
  "Systems/pa28-ground-reactions.xml"
  "Systems/pa28-libraries.xml"
  "Systems/pa28-crash-stress.xml"
  "Systems/pa28-electrical.xml"
  "Systems/pa28-engine.xml"
  "Systems/pa28-fuel.xml"
  "Systems/pa28-cockpit.xml"
  "Engines/lycoming-O-360-A4A.xml"
  "Engines/fixed-pitch-2-blade.xml"
)
for rel in "\${required_base[@]}"; do
  if [[ ! -f "$DEST/$rel" ]]; then
    echo "Base PA28 package dependency is missing: $DEST/$rel" >&2
    echo "Install/update the FGMEMBERS PA28 package first, or set PA28_DIR." >&2
    exit 1
  fi
done

python3 "$REPO_ROOT/aircraft/fleet-round/tests/test_pa28_archer_fdm.py"

mkdir -p "$DEST/Systems" "$BACKUP/Systems"
for rel in "\${required_source[@]}"; do
  if [[ -e "$DEST/$rel" ]]; then
    mkdir -p "$BACKUP/$(dirname -- "$rel")"
    cp -a -- "$DEST/$rel" "$BACKUP/$rel"
  fi
done

install -m 0644 "$SOURCE/PA28-181-MGA.xml" "$DEST/PA28-181-MGA.xml"
install -m 0644 "$SOURCE/PA28-181-MGA-set.xml" "$DEST/PA28-181-MGA-set.xml"
install -m 0644 "$SOURCE/PA28-181-MGA-trainer-set.xml" "$DEST/PA28-181-MGA-trainer-set.xml"
install -m 0644 "$SOURCE/Systems/pa28-fcs-mga.xml" "$DEST/Systems/pa28-fcs-mga.xml"

printf 'Installed Archer-specific FDM and FCS into %s\n' "$DEST"
printf 'Previous files backed up under %s\n' "$BACKUP"
printf 'Apply the Archer control profile with: python3 %s/aircraft/fleet-round/tools/round3/set_schemes.py\n' "$REPO_ROOT"
