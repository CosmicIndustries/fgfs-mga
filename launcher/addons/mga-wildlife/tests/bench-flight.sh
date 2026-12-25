#!/usr/bin/env bash
# Fly the bench pattern with mga-wildlife and its probe, then check the log (fgfs-mga, GPL-2.0-or-later).
#   bash launcher/addons/mga-wildlife/tests/bench-flight.sh [RUN_NAME] [-- more fgfs-mga words]
# Needs the cloud bench (tests/bench/setup-fg-bench.sh). Never on the board.
# Checks, from the probe's lines in FlightGear's log:
#   - the add-on loaded and sparrows lived near the aircraft by day;
#   - the demo swarm on the takeoff path was crossed and left splats;
#   - no animal went faster than its limit plus the wind, changed speed faster than its acceleration
#     limit, or went below the ground (probe counters stay 0);
#   - test vultures were drawn, and the unaware one gliding head-on into the climb-out was struck;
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
  --prop:/sim/mga-wildlife-probe/test-animals=1 --prop:/sim/mga-wildlife-probe/test-santa-at=45 "$@"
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
(( $(maxval tv) > 0 && $(maxval bv) > 0 )) && ok "vultures in the air (turkey $(maxval tv), black $(maxval bv) at most)" || bad "no vultures drawn"
grep -aq "mga-wildlife: bird strike, turkey vulture" "$log" && ok "vulture strike recorded: $(grep -a "mga-wildlife: bird strike, turkey vulture" "$log" | head -1 | sed 's/.*bird strike, //')" || bad "no vulture strike recorded (head-on test bird)"
(( $(maxval hog) > 0 )) && ok "feral hogs near the aircraft (most at once: $(maxval hog))" || bad "no feral hogs drawn"
(( $(maxval turkey) > 0 )) && ok "wild turkeys near the aircraft (most at once: $(maxval turkey))" || bad "no wild turkeys drawn"
(( $(val flushed) > 0 )) && ok "turkeys the takeoff roll flushed into the air: $(val flushed)" || bad "no turkey flushed"
# Songbird colour swaps: the bench flies at Honolulu, outside Georgia, so every flock is the plain small songbird
(( $(maxval bird_kinds) == 1 && $(maxval named_birds) == 0 )) && ok "outside Georgia every flock is the plain small songbird" || bad "Georgia songbirds drawn outside Georgia (kinds $(maxval bird_kinds), named $(maxval named_birds))"
# Santa's plane: the probe presses Test Santa's plane at 45 s; on December 24 and 25 more passes come by themselves.
sp=$(maxval santa_passes); sp=${sp:-0}
if grep -qa "holiday christmas" "$log"; then want="at least 1"; (( sp >= 1 )) && okp=1 || okp=0; else want="1 (only the test)"; (( sp == 1 )) && okp=1 || okp=0; fi
(( okp && $(maxval santa_vis) == 1 )) && ok "Santa's plane drawn ($sp passes; $want expected), nearest $(grep -a "wildlife-probe: t=" "$log" | sed -n 's/.* santa_d=\([0-9]*\).*/\1/p' | grep -v '^0$' | sort -g | head -1) m" || bad "Santa's plane: $sp passes (want $want), drawn $(maxval santa_vis)"
(( $(maxval rabbit) > 0 )) && ok "eastern cottontails near the aircraft (most at once: $(maxval rabbit))" || bad "no cottontails drawn"
# Sea life: the test humpbacks and dolphins come up to breathe; the whale blows; the low climb-out makes the
# whales dive early and brings the 1,000 ft rule tip.
(( $(maxval whale) > 0 && $(maxval dolphin) > 0 )) && ok "whales and dolphins near the aircraft (most at once: whales $(maxval whale), dolphins $(maxval dolphin))" || bad "no whales or dolphins"
(( $(maxval sea_up) > 0 && $(val surfacings) > 0 )) && ok "sea animals came up to breathe: $(val surfacings) times; at the surface at most at once: $(maxval sea_up)" || bad "no sea animal surfaced"
(( $(maxval blows) > 0 )) && ok "whale blows seen (most at once: $(maxval blows))" || bad "no whale blow drawn"
(( $(val too_close) > 0 )) && ok "whale-approach rule tip: $(grep -a "mga-wildlife: You are within" "$log" | head -1 | sed 's/.*mga-wildlife: //')" || bad "no whale-approach rule tip"
echo "      whales and dolphins that dived early under the low pass: $(val dived_early)"
# Holidays by the sim's date: on December 24 one deer in each herd has the red nose; on Thanksgiving every
# turkey wears the hat and the one on the centreline is pardoned, not struck.
# When the launcher handed over a fence file, the add-on must be able to read it (FlightGear refused it on the board)
if grep -aq "fence file not readable\|fences.txt' denied" "$log"; then bad "the fence file was refused: $(grep -a "fence file not readable\|fences.txt' denied" "$log" | head -1 | sed 's/.*nasal *//')"; fi
if grep -aq "mga-wildlife: holiday december-24" "$log"; then
  (( $(maxval rednose) > 0 )) && ok "December 24: deer with the red nose at most at once: $(maxval rednose)" || bad "December 24 but no red nose drawn"
fi
if grep -aq "mga-wildlife: holiday thanksgiving" "$log"; then
  (( $(maxval hats) > 0 )) && ok "Thanksgiving: turkeys in hats at most at once: $(maxval hats)" || bad "Thanksgiving but no hats"
  grep -aq "mga-wildlife: wild turkey pardoned" "$log" && ! grep -aq "ground strike, wild turkey" "$log" \
    && ok "Thanksgiving: the centreline turkey was pardoned, no turkey strike" || bad "Thanksgiving turkey not pardoned"
fi
# Easter Sunday: giant eggs in the grass beside the nearest runway, and none on any other day.
if grep -aq "mga-wildlife: holiday easter" "$log"; then
  (( $(maxval eggs) > 0 )) && ok "Easter: $(grep -a "Easter eggs beside" "$log" | head -1 | sed 's/.*mga-wildlife: //'), drawn at most: $(maxval eggs)" || bad "Easter but no eggs drawn"
else
  (( $(maxval eggs) == 0 )) && ok "no Easter eggs (not Easter Sunday, or Holiday moon not Denominational)" || bad "eggs drawn when it is not Easter in Denominational"
fi
# Pilot cues: engine power is read; with the landing light on in twilight, deer in the beam notice sooner.
(( $(echo "$(maxval power) > 0.5" | bc -l) )) && ok "engine power read (most: $(maxval power))" || bad "engine power not read"
if (( $(maxval light) > 0 )); then
  (( $(maxval lit_noticed) > 0 )) && ok "landing light: animals that noticed the aircraft in its beam: $(maxval lit_noticed)" || bad "landing light on but no animal noticed in its beam"
fi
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
