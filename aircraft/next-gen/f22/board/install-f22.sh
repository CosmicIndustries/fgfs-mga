#!/bin/bash
# install-f22.sh REPO_F22_DIR: install the Cosmic F-22 files (flight model, engine, set/sound/model files and
# the afterburner, boom and Nasal additions) into the FGAddon F-22 folder, backing up what they replace to
# ~/cosmic-fleet/f22/backup-DATE.tgz first.
set -euo pipefail
SRC=${1:?usage: install-f22.sh path/to/aircraft/next-gen/f22}
DST=$HOME/.fgfs/Aircraft-eval/Lockheed-Martin-FA-22A-Raptor
mkdir -p $HOME/cosmic-fleet/f22
B=$HOME/cosmic-fleet/f22/backup-$(date +%Y%m%d-%H%M%S).tgz
tar -czf "$B" -C "$DST" f22-cosmic.xml Engines/F119-PW-100-cosmic.xml f22-cosmic-set.xml F-22-cosmic-sound.xml Models/F-22-cosmic-Model.xml
echo "backup: $B"
cp "$SRC/f22-cosmic.xml" "$DST/"
cp "$SRC/Engines/F119-PW-100-cosmic.xml" "$DST/Engines/"
cp -r "$SRC/fgaddon/." "$DST/"
echo installed
