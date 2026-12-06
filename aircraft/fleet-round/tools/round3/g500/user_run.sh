#!/bin/bash
# user_run.sh NAME...  Start each plane the way the user does (plain "fgfs-mga NAME", default preset, sticks and
# photo scenery as configured), only adding a telnet port; then look at the panel, screenshot it and collect every
# FG1000 / canvas / Nasal line from the log. One FlightGear at a time under the board lock.
L=/tmp/fgfs-board.lock; R=~/cosmic-fleet/round3; G=$R/g500diag; port=5511
mkdir -p $G
while true; do
  q=0
  while [ $q -lt 3 ]; do
    if [ -e $L ] || pgrep -x fgfs >/dev/null || pgrep -f scenery_test.sh >/dev/null; then q=0; else q=$((q+1)); fi
    sleep 1
  done
  if ( set -o noclobber; echo "fleet-models $(date +%T)" > $L ) 2>/dev/null; then break; fi
done
for n in "$@"; do
  log=$G/$n.log; res=$G/$n.result; : > $res
  setsid ~/.local/bin/fgfs-mga "$n" -- --telnet=$port > "$log" 2>&1 &
  lp=$!; t0=$(date +%s); ok=0
  while [ $(( $(date +%s) - t0 )) -lt 420 ]; do
    sleep 5
    pgrep -g $lp -x fgfs >/dev/null || { echo "EXITED early" >> $res; break; }
    s=$(timeout 30 python3 ~/cosmic-fleet/tools/probe1.py $port /sim/sceneryloaded 2>/dev/null)
    if [ "$s" = "true" ] || [ "$s" = "1" ]; then ok=1; echo "scenery loaded at $(( $(date +%s) - t0 ))s" >> $res; break; fi
  done
  if [ $ok = 1 ]; then
    sleep 25
    timeout 60 python3 $R/g500/live_shot.py $port $G/$n-pilot.png -16 8 >> $res 2>&1
    sleep 20
    timeout 60 python3 $R/g500/live_shot.py $port $G/$n-pilot-later.png -16 8 >> $res 2>&1
    echo "MemAvailable $(awk '/MemAvailable/{print $2}' /proc/meminfo) kB" >> $res
  fi
  kill -TERM -- -$lp 2>/dev/null; sleep 5; kill -KILL -- -$lp 2>/dev/null
  echo "--- launcher line:" >> $res; head -1 $log >> $res
  echo "--- FG1000 / glass / canvas / nasal lines:" >> $res
  grep -aiE "fg1000|cosmic glass|canvas|nasal.*error|runtime error|HardKey|PFD|glass" "$log" | grep -viE "svg layer|Widget.nas" | sort | uniq -c | sort -rn | head -30 >> $res
  echo DONE >> $res
  sleep 5
done
grep -q fleet-models $L && rm -f $L
echo "all done $(date +%T)" >> $G/status.txt
