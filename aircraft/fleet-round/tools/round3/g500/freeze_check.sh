#!/bin/bash
# freeze_check.sh NAME...: start each plane like the user (sound off), then freeze_diag.py switches the electrics
# on one at a time and checks the sim keeps running; on a hang it takes a gdb backtrace. Under the board lock.
L=/tmp/fgfs-board.lock; R=~/cosmic-fleet/round3; G=$R/g5check; port=5511
S=$G/status.txt
while true; do
  q=0
  while [ $q -lt 3 ]; do
    if [ -e $L ] || pgrep -x fgfs >/dev/null || pgrep -f scenery_test.sh >/dev/null; then q=0; else q=$((q+1)); fi
    sleep 1
  done
  if ( set -o noclobber; echo "fleet-models $(date +%T)" > $L ) 2>/dev/null; then break; fi
done
echo "freeze check lock $(date +%T)" >> $S
for n in "$@"; do
  log=$G/$n-freeze.log
  setsid ~/.local/bin/fgfs-mga "$n" -- --telnet=$port --disable-sound > "$log" 2>&1 &
  lp=$!; t0=$(date +%s); ok=0
  while [ $(( $(date +%s) - t0 )) -lt 420 ]; do
    sleep 5
    pgrep -g $lp -x fgfs >/dev/null || break
    s=$(timeout 30 python3 ~/cosmic-fleet/tools/probe1.py $port /sim/sceneryloaded 2>/dev/null)
    if [ "$s" = "true" ] || [ "$s" = "1" ]; then ok=1; break; fi
  done
  if [ $ok = 1 ]; then
    sleep 20
    fp=$(pgrep -g $lp -x fgfs | head -1)
    timeout 400 python3 $R/g500/freeze_diag.py $port $fp $G/$n-freeze.txt
  else
    echo "no scenery" > $G/$n-freeze.txt
  fi
  kill -TERM -- -$lp 2>/dev/null; sleep 5; kill -KILL -- -$lp 2>/dev/null
  echo "$n freeze check done $(date +%T)" >> $S
  sleep 5
done
grep -q fleet-models $L && rm -f $L
echo "freeze check all done $(date +%T)" >> $S
