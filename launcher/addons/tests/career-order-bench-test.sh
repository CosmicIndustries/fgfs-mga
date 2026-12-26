#!/usr/bin/env bash
# Bench test: career missions open in order (mga-career progress.nas; fgfs-mga, GPL-2.0-or-later).
#   bash launcher/addons/tests/career-order-bench-test.sh
# Flies the Warrior on the cloud bench at PHNL in a separate career (order-check) whose ledger already has a paid
# lesson and whose missions file has a finished fish survey, with the test-only order-driver add-on.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADD="$(cd "$HERE/.." && pwd)"; REPO="$(cd "$ADD/../.." && pwd)"; CAR="$ADD/mga-career"
BENCH="${BENCH:-$HOME/fgbench}"; BH="$BENCH/home"
fail=0; ok() { printf 'PASS  %s\n' "$*"; }; bad() { printf 'FAIL  %s\n' "$*"; fail=1; }
work="$(mktemp -d)"; trap 'rm -rf -- "$work"' EXIT
E="$BH/.fgfs/Export/mga-career-order-check"
rm -rf -- "$E"; mkdir -p "$E"
echo '{"schema":"mga-career-ledger/1","kind":"start","amount_cents":50000,"balance_cents":50000}' > "$E/ledger.jsonl"
echo '{"schema":"mga-career-ledger/1","kind":"lesson","amount_cents":8636,"balance_cents":58636,"lesson":"warrior-pattern"}' >> "$E/ledger.jsonl"
echo '{"schema":"mga-career-mission/1","mission":"fish-passage-survey","outcome":"all five photographed","paid_cents":0}' > "$E/missions.jsonl"
printf '<?xml version="1.0"?>\n<PropertyList><enabled type="bool">true</enabled><balance-cents type="double">58636</balance-cents><hobbs-hours type="double">0</hobbs-hours></PropertyList>\n' > "$E/career.xml"
log="$BH/.fgfs/fgfs.log"; : > "$log"
HOME="$BH" bash "$REPO/launcher/src/fgfs-mga" warrior balanced --aa 0 --airport PHNL --runway 08L \
  --addons "$CAR $HERE/order-driver" -- --disable-sound --disable-real-weather-fetch --geometry=1024x576 \
  --prop:string:/sim/mga-career/profile=order-check --prop:/sim/mga-career/screenshots=false \
  "--metar=PHNL 241000Z 00000KT 9999 SKC 24/18 A3000" --timeofday=noon > "$work/fg.txt" 2>&1 &
pid=$!
for _ in $(seq 1 200); do sleep 3; grep -aq "order-driver: done" "$log" && break; kill -0 "$pid" 2>/dev/null || break; done
kill "$pid" 2>/dev/null; sleep 3; pkill -f "src/Main/fgfs" 2>/dev/null
grep -a "order-driver: \|mga-career: Career" "$log" | sed 's/.*\(order-driver: \|mga-career: \)/  \1/'
grep -aq "order-driver: done" "$log" && ok "driver ran every step" || bad "driver did not finish"
grep -aq "order-driver: FAIL" "$log" && bad "driver checks" || ok "driver checks"
grep -q '<bigfoot type="bool">true</bigfoot>' "$E/career.xml" && ok "career.xml keeps the progress" || bad "progress not in career.xml"
exit $fail
