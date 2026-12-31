#!/usr/bin/env bash
# Checks the 2024.1.7 patch stack against upstream FlightGear/SimGear 2024.1.7 (fgfs-mga, Dec 31 2026, after the add-on de-dupe fix of Dec 29):
#   1. the tags are the commits in UPSTREAM.txt
#   2. prep.sh's patches apply on plain 2024.1.7 (SimGear and FlightGear)
#   3. apply-launcher-menu.sh's stages stack and match the bundle, put the launcher in, and a second run finds it in place
# Needs git and network (shallow clones from gitlab.com). Writes only under a temporary folder.
set -Eeuo pipefail
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
want() { sed -n "s/^$1: \([0-9a-f]\{40\}\).*/\1/p" "$HERE/UPSTREAM.txt"; }
for r in simgear flightgear; do
  git -c advice.detachedHead=false clone -q --depth 1 --branch 2024.1.7 "https://gitlab.com/flightgear/$r.git" "$T/$r"
  got=$(git -C "$T/$r" rev-parse HEAD)
  [[ "$got" == "$(want $r)" ]] || { echo "FAIL: $r tag 2024.1.7 is $got, UPSTREAM.txt says $(want $r)"; exit 1; }
done
echo "PASS: tags match UPSTREAM.txt"
git -C "$T/simgear" apply --check "$HERE/simgear-mga-on-2024.1.7.patch" "$HERE/simgear-sky-sun-color.patch" "$HERE/simgear-sky-moon-place.patch"
echo "PASS: SimGear patches apply"
git -C "$T/flightgear" apply --check "$HERE/flightgear-mga-on-2024.1.7.patch" "$HERE/flightgear-sky-sun-moon-distance.patch" "$HERE/flightgear-sky-texture-path.patch"
echo "PASS: FlightGear base and sky patches apply"
out=$(FG="$T/flightgear" BACKUPS="$T/bk" bash "$HERE/apply-launcher-menu.sh" 2>&1) || { echo "$out"; echo "FAIL: apply-launcher-menu.sh"; exit 1; }
echo "$out" | grep -q "Done." || { echo "$out"; echo "FAIL: launcher not put in"; exit 1; }
out=$(FG="$T/flightgear" BACKUPS="$T/bk" bash "$HERE/apply-launcher-menu.sh" 2>&1)
echo "$out" | grep -q "Everything is already in place" || { echo "$out"; echo "FAIL: second run not idempotent"; exit 1; }
echo "PASS: launcher stages stack, match the bundle, and apply once"
