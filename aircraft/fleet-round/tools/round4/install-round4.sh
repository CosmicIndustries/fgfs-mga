#!/bin/bash
# install-round4.sh SRC: install round 4 (Air Tractor spray system) from a checkout of aircraft/fleet-round.
# Backs up both installed Air Tractors first, to ~/cosmic-fleet/round4/backup-DATE.tgz.
set -euo pipefail
SRC=${1:?usage: install-round4.sh FLEET_ROUND_DIR}
AC=$HOME/.fgfs/Aircraft
FGROOT=$HOME/.fgfs/fgdata_2024_1
mkdir -p $HOME/cosmic-fleet/round4
B=$HOME/cosmic-fleet/round4/backup-$(date +%Y%m%d-%H%M%S).tgz
tar -czf "$B" -C "$AC" Cosmic-AT502B Cosmic-AT802
echo "backup: $B"
[ -f "$FGROOT/Fonts/courier-bold.txf" ] || export COSMIC_GUIDANCE_FONT=helvetica_medium.txf
OUT=$(mktemp -d)
python3 "$SRC/tools/round4/make_round4.py" "$OUT"
for P in AT502B AT802; do
  D=$AC/Cosmic-$P
  cp "$OUT/Cosmic-$P/Nasal/ag.nas" "$D/Nasal/ag.nas"
  cp "$OUT/Cosmic-$P/Models/spray-fx.xml" "$OUT/Cosmic-$P/Models/spray-droplet.png" "$D/Models/"
  cp -r "$OUT/Cosmic-$P/Models/cockpit/." "$D/Models/cockpit/"
  python3 "$SRC/tools/round4/patch_installed.py" "$D"
  xmllint --noout "$D"/*-set.xml "$D/Models/Cosmic-$P.xml" "$D/Models/spray-fx.xml" "$D/Models/cockpit/cockpit.xml"
done
rm -rf "$OUT"
echo "round 4 installed"
