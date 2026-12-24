#!/usr/bin/env bash
# Fly the bench pattern with mga-wildlife and its probe, then check the log (fgfs-mga, GPL-2.0-or-later).
#   bash launcher/addons/mga-wildlife/tests/bench-flight.sh [RUN_NAME] [-- more fgfs-mga words]
# Needs the cloud bench (tests/bench/setup-fg-bench.sh). Never on the board.
# Checks, from the probe's lines in FlightGear's log:
#   - the add-on loaded and sparrows lived near the aircraft by day;
#   - the demo swarm on the takeoff path was crossed and left splats;
#   - no animal went faster than its limit plus the wind, changed speed faster than its acceleration
#     limit, or went below the ground (probe counters stay 0);
#   - no Nasal errors from the add-on.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/../../../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"
RUN="${1:-wildlife-$(date -u +%H%M%S)}"; shift || true
[[ "${1:-}" == "--" ]] && shift
out="$BENCH/home/.fgfs/Export/bench"
bash "$repo/tests/bench/fly-pattern.sh" "$RUN" --addons \
  "$repo/tests/bench/addons/bench-pattern $here/.. $here/wildlife-probe" \
  --prop:/sim/mga-wildlife-probe/test-animals=1 "$@"
rc=$?
log="$out/$RUN.fgfs.log"
[[ -f "$log" ]] || { echo "FAIL no log"; exit 1; }
fails=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fails=$((fails+1)); }
[[ $rc -eq 0 ]] && ok "pattern flown" || bad "pattern not completed (fly-pattern exit $rc)"
grep -q "mga-wildlife: ready" "$log" && ok "add-on loaded" || bad "add-on did not load"
last="$(grep -a "wildlife-probe: t=" "$log" | tail -1 | sed 's/.*wildlife-probe: //')"
echo "last probe line: $last"
val() { sed -n "s/.* $1=\([0-9.-]*\).*/\1/p" <<<" $last"; }
maxval() { grep -a "wildlife-probe: t=" "$log" | sed -n "s/.* $1=\([0-9.]*\).*/\1/p" | sort -g | tail -1; }
(( $(maxval sparrow) > 0 )) && ok "sparrows near the aircraft (most at once: $(maxval sparrow))" || bad "no sparrows"
(( $(maxval deer) > 0 )) && ok "deer near the aircraft (most at once: $(maxval deer)), fastest ground animal $(val ground_v) m/s" || bad "no deer"
grep -aq "mga-wildlife: ground strike, white-tailed deer" "$log" && ok "deer strike recorded: $(grep -a "mga-wildlife: ground strike" "$log" | head -1 | sed 's/.*ground strike, //')" || bad "no deer strike recorded"
fled="$(val fled)"
[[ -n "$fled" && "$fled" != "0" ]] && ok "deer that noticed the takeoff roll and ran: $fled" || bad "no deer ran from the takeoff roll"
(( $(val insects) > 0 )) && ok "insects hit: $(val insects), on the windshield: $(val windshield)" || bad "no insects hit"
(( $(val splats) > 0 )) && ok "splats on the windshield: $(val splats)" || bad "no splats"
for k in bad_speed bad_accel bad_ground; do
  [[ "$(val $k)" == 0 ]] && ok "$k = 0" || bad "$k = $(val $k)"
done
echo "fastest animal seen: $(val worst_v) m/s; strikes: $(val strikes)"
# Errors whose stack (the "at" and "called from" lines) runs through the add-on's own files.
errs="$(grep -a -A8 "Nasal runtime error" "$log" | grep -a -E "  (at|called from:?) " | grep -a "mga-wildlife" | head -10)"
if [[ -n "$errs" ]]; then bad "Nasal errors from the add-on:"; echo "$errs"
else ok "no Nasal errors from the add-on"; fi
echo "log: $log"
(( fails == 0 ))
