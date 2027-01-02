#!/usr/bin/env bash
# fgfs-mga gui (fg-rock5b): which FlightGear opens the launcher, a lone -- dropped, and the note when that
# FlightGear lacks the launcher menus or the Career page. Throwaway HOME with stand-in fgfs scripts. GPL-2.0-or-later.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; TOOL="$HERE/../fg-rock5b"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T"; export FGFS_MGA_CONF="$T/conf"; : > "$FGFS_MGA_CONF"
N=0; F=0; ok() { N=$((N+1)); echo "PASS  $*"; }; bad() { N=$((N+1)); F=$((F+1)); echo "FAIL  $*"; }
fake() { mkdir -p "$(dirname "$1")"; printf '#!/bin/bash\n# %s\necho "RAN %s FG_HOME=${FG_HOME:-} $*"\n' "$2" "$1" > "$1"; chmod +x "$1"; }
AW="$T/builds/flightgear-2024.1.7/build-aeonwave/src/Main/fgfs"; OA="$T/builds/flightgear-2024.1.7/build/src/Main/fgfs"
SYS="$T/sys/fgfs"; echo "FGFS_BIN_SYSTEM=$SYS" > "$FGFS_MGA_CONF"
fake "$SYS" "old"
out="$(bash "$TOOL" -- --prop:/a=1 2>&1)"
grep -q "RAN $SYS" <<<"$out" && ok "no 2024.1.7 build: the system FlightGear" || bad "system fallback: $out"
grep -q "FG_HOME=$HOME/.fgfs" <<<"$out" && ok "GUI launcher receives the configured FG_HOME" || bad "GUI FG_HOME environment: $out"
grep -q "built before the launcher menus" <<<"$out" && ok "says an old FlightGear lacks the menus, with the rebuild command" || bad "no old-build note"
grep -q -- "--prop:/a=1" <<<"$out" && ! grep -q -- " -- " <<<"$out" && ok "lone -- dropped, the option kept" || bad "args: $out"

# GUI launches must carry configured add-ons into FlightGear's launcher process.
ADDON_ROOT="$HOME/.fgfs/FlightGear-2024.1-Addons-MGA"
MENU="$ADDON_ROOT/mga-menu"
WILDLIFE="$ADDON_ROOT/mga-wildlife"
AMBIENT="$ADDON_ROOT/mga-ambient"
mkdir -p "$MENU" "$WILDLIFE" "$AMBIENT"
printf '<PropertyList><addon><identifier>org.cosmicindustries.mga-menu</identifier></addon></PropertyList>\n' > "$MENU/addon-metadata.xml"
printf '<PropertyList><addon><identifier>org.cosmicindustries.mga-wildlife</identifier></addon></PropertyList>\n' > "$WILDLIFE/addon-metadata.xml"
printf '<PropertyList><addon><identifier>org.cosmicindustries.mga-ambient</identifier></addon></PropertyList>\n' > "$AMBIENT/addon-metadata.xml"
printf '\nADDONS="mga-menu mga-wildlife mga-ambient"\n' >> "$FGFS_MGA_CONF"
mkdir -p "$HOME/.fgfs/FlightGear"
cat > "$HOME/.fgfs/FlightGear/FlightGear_2024.1.ini" <<EOF
[addon-modules]
1\\enable=true
1\\path=$WILDLIFE
2\\enable=false
2\\path=$MENU
3\\enable=false
3\\path=$AMBIENT
size=3
EOF
out="$(bash "$TOOL" -- --prop:/sim/test=1 2>&1)"
grep -q -- "--addon=$MENU" <<<"$out" && ok "GUI passes mga-menu into the launcher" || bad "GUI did not pass mga-menu: $out"
grep -q -- "--addon=$AMBIENT" <<<"$out" && ok "GUI passes mga-ambient into the launcher" || bad "GUI did not pass mga-ambient: $out"
! grep -q -- "--addon=$WILDLIFE" <<<"$out" && ok "GUI avoids duplicating an add-on already enabled in the launcher" || bad "GUI duplicated enabled add-on: $out"
grep -q -- "--prop:/sim/test=1" <<<"$out" && ok "GUI keeps board-supplied FlightGear properties" || bad "GUI dropped FlightGear property: $out"
out="$(bash "$TOOL" --no-addons -- --prop:/sim/test=1 2>&1)"
! grep -q -- "--addon=" <<<"$out" && ok "--no-addons disables GUI add-on injection" || bad "--no-addons still passed add-ons: $out"
grep -q -- "--prop:/sim/test=1" <<<"$out" && ok "--no-addons still passes FlightGear properties" || bad "--no-addons dropped FlightGear property"
out="$(bash "$TOOL" --addons "mga-menu" 2>&1)"
grep -q -- "--addon=$MENU" <<<"$out" && ! grep -q -- "--addon=$WILDLIFE" <<<"$out" && ! grep -q -- "--addon=$AMBIENT" <<<"$out" && ok "--addons restricts the GUI to the requested add-ons" || bad "--addons selection: $out"
rm -f "$HOME/.fgfs/FlightGear/FlightGear_2024.1.ini"
out="$(bash "$TOOL" 2>&1)"
grep -q -- "--addon=$MENU" <<<"$out" && grep -q -- "--addon=$WILDLIFE" <<<"$out" && grep -q -- "--addon=$AMBIENT" <<<"$out" && ok "GUI loads all three installed MGA world add-ons when not preloaded" || bad "GUI did not load all world add-ons: $out"
printf '\nADDONS=""\n' >> "$FGFS_MGA_CONF"
out="$(bash "$TOOL" 2>&1)"
! grep -q -- "--addon=" <<<"$out" && ok "an explicitly empty ADDONS config remains an opt-out" || bad "empty ADDONS was not respected: $out"
# A fresh default config must resolve both MGA-tree add-ons and launcher-extras in its separate install root.
printf 'FGFS_BIN_SYSTEM="%s"\n' "$SYS" > "$FGFS_MGA_CONF"
MGA_ROOT="$HOME/.fgfs/FlightGear-2024.1-Addons-MGA"
EXTRA_ROOT="$HOME/.fgfs/fgfs-mga-addons/mga-launcher-extras"
for a in mga-gtn mga-lightbar; do
  mkdir -p "$MGA_ROOT/$a"
  printf '<PropertyList><addon><identifier>org.cosmicindustries.%s</identifier></addon></PropertyList>\n' "$a" > "$MGA_ROOT/$a/addon-metadata.xml"
done
mkdir -p "$EXTRA_ROOT"
printf '<PropertyList><addon><identifier>org.cosmicindustries.mga-launcher-extras</identifier></addon></PropertyList>\n' > "$EXTRA_ROOT/addon-metadata.xml"
out="$(bash "$TOOL" 2>&1)"
grep -q -- "--addon=$MGA_ROOT/mga-gtn" <<<"$out" && ok "GUI resolves the GTN add-on from the MGA add-on root" || bad "GUI did not find mga-gtn: $out"
grep -q -- "--addon=$MGA_ROOT/mga-lightbar" <<<"$out" && ok "GUI resolves the ag lightbar add-on from the MGA add-on root" || bad "GUI did not find mga-lightbar: $out"
grep -q -- "--addon=$EXTRA_ROOT" <<<"$out" && ok "GUI resolves launcher-extras from the separate fgfs-mga-addons root" || bad "GUI did not find mga-launcher-extras: $out"
CUSTOM_ROOT="$HOME/.fgfs/custom-addons"
mkdir -p "$CUSTOM_ROOT"
printf 'FGFS_BIN_SYSTEM="%s"\nADDON_DIRS="%s"\n' "$SYS" "$CUSTOM_ROOT" > "$FGFS_MGA_CONF"
out="$(bash "$TOOL" 2>&1)"
grep -q -- "--addon=$EXTRA_ROOT" <<<"$out" && ok "GUI appends launcher-extras root to a custom ADDON_DIRS list" || bad "custom ADDON_DIRS hid launcher-extras: $out"

fake "$OA" "startMgaTool"
out="$(bash "$TOOL" 2>&1)"
grep -q "RAN $OA" <<<"$out" && ok "the 2024.1.7 OpenAL build before the system one" || bad "openal pick: $out"
grep -q "not the full Career page" <<<"$out" && ok "menus without the Career page are named" || bad "no career-page note"
fake "$AW" "startMgaTool requestMgaCareer"
out="$(bash "$TOOL" 2>&1)"
grep -q "RAN $AW" <<<"$out" && grep -q "sound/backend=aeonwave" <<<"$out" && ok "the AeonWave build first, with its sound options" || bad "aeonwave pick: $out"
! grep -q "built before\|not the full" <<<"$out" && ok "no note when the Career page is in" || bad "needless note"
grep -q "flightgear-2024.1.8/apply-launcher-menu.sh" <<<"$(bash "$TOOL" 2>&1 </dev/null; FGFS_GUI_BIN="$SYS" bash "$TOOL" 2>&1)" && ok "a build outside a versioned folder gets the newest (2024.1.8) patch folder" || bad "default patch folder"
A18="$T/builds/flightgear-2024.1.8/build-aeonwave/src/Main/fgfs"; fake "$A18" "startMgaTool"
out="$(FGFS_BIN_AEONWAVE_NEW="$A18" bash "$TOOL" 2>&1)"
grep -q "RAN $A18" <<<"$out" && grep -q "flightgear-2024.1.8/apply-launcher-menu.sh" <<<"$out" && ok "a 2024.1.8 build from the config opens, and its note names the 2024.1.8 folder" || bad "2024.1.8: $out"
out="$(FGFS_BIN_AEONWAVE_NEW=/nonexistent bash "$TOOL" 2>&1)"; grep -q "flightgear-2024.1.7/apply-launcher-menu.sh" <<<"$out" || grep -q "RAN $AW" <<<"$out" && ok "a 2024.1.7 build keeps the 2024.1.7 folder" || bad "2024.1.7 folder: $out"
echo "NEW_BUILD=0" >> "$FGFS_MGA_CONF"
out="$(bash "$TOOL" 2>&1)"; grep -q "RAN $SYS" <<<"$out" && ok "NEW_BUILD=0 keeps the system FlightGear" || bad "NEW_BUILD=0: $out"
echo "FGFS_GUI_BIN=$OA" >> "$FGFS_MGA_CONF"
out="$(bash "$TOOL" 2>&1)"; grep -q "RAN $OA" <<<"$out" && ok "FGFS_GUI_BIN picks one by hand" || bad "FGFS_GUI_BIN: $out"
echo; echo "$N checks, $F failed"; (( F == 0 ))
