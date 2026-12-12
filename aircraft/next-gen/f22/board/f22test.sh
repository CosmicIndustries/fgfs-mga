#!/bin/bash
# f22test.sh: one 2-minute check of the Cosmic F-22 through fgfs-mga (temporary FG_HOME, board lock, sound off).
# In the air at 3,000 ft, Mach 1.2, full burner: chase shot of the plume, front quarter, then the fly-by view
# (logs when the outside listener is ahead of the Mach cone and each boom). At 60 s the throttle comes back to
# 90% for 4 s and goes forward again, to log the burner going out and lighting again.
OUT=$HOME/cosmic-fleet/f22/test
mkdir -p "$OUT"; rm -f "$OUT"/*.png "$OUT"/*.log
NAS=$HOME/.fgfs/Aircraft-eval/Lockheed-Martin-FA-22A-Raptor/Nasal/cosmic-supersonic.nas
export DISPLAY=:0
exec 9>/tmp/fgfs-board.lock; flock -w 20 9 || { echo LOCK_HELD > $OUT/status; exit 1; }
echo RUNNING > $OUT/status
cp "$NAS" /tmp/f22test-nas.bak
cat >> "$NAS" <<'NASEOF'
# --- temporary test block, removed after the run
setlistener("/sim/signals/fdm-initialized", func(n) {
  if (!n.getBoolValue()) return;
  var t0 = getprop("/sim/time/elapsed-sec");
  var done = {};
  var at = func(t, k, f) { if (t >= k and !done[k ~ ""]) { done[k ~ ""] = 1; f(); } };
  var seq = maketimer(0.5, func {
    var t = getprop("/sim/time/elapsed-sec") - t0;
    var thr = (t >= 60 and t < 64) ? 0.9 : 1.0;
    for (var i = 0; i < 2; i += 1) setprop("/controls/engines/engine[" ~ i ~ "]/throttle", thr);
    var cam = func(v, h, p) { setprop("/sim/current-view/view-number", v); setprop("/sim/current-view/heading-offset-deg", h); setprop("/sim/current-view/pitch-offset-deg", p); };
    var snap = func(w) { fgcommand("screen-capture"); print("F22SHOT " ~ w); };
    # Dec 10 2026 polish check: the F-22 HUD in the cockpit, then whether the engines stay audible from eyes that
    # ride along behind the jet (chase, helicopter) and go quiet from eyes ahead or abeam of the Mach cone.
    at(t, 1, func { setprop("/sim/hud/visibility[1]", 1); setprop("/controls/gear/gear-down", 0); cam(0, 0, -4); });
    at(t, 6, func snap("cockpit with the F-22 HUD"));
    at(t, 7, func { setprop("/sim/hud/visibility[1]", 0); cam(2, 0, 0); });
    at(t, 14, func snap("chase full burner (engines should be heard)"));
    at(t, 15, func cam(1, 0, 0));
    at(t, 22, func cam(1, 180, -5));
    at(t, 27, func snap("helicopter eye out in front (quiet)"));
    at(t, 28, func cam(1, 90, -5));
    at(t, 34, func cam(1, 160, -6));
    at(t, 35, func setprop("/sim/current-view/view-number", 6));
    at(t, 58, func cam(2, 0, 0));
    at(t, 61, func snap("throttle back to 90 percent"));
    at(t, 68, func snap("burner relit"));
    printf("F22 t=%.1f mach=%.2f alt=%.0f pitch=%.1f roll=%.1f g=%.2f view=%s thr=%.2f n2=%.1f/%.1f b0=%.2f b1=%.2f aug=%d thrust=%.0f silent=%d eyec=%.2f hoff=%.0f boom=%d booms=%d vol=%.2f hud=%s",
      t, getprop("/velocities/mach") or 0, getprop("/position/altitude-ft") or 0, getprop("/orientation/pitch-deg") or 0, getprop("/orientation/roll-deg") or 0,
      -(getprop("/fdm/jsbsim/accelerations/n-pilot-z-norm") or 0), getprop("/sim/current-view/name") or "", thr,
      getprop("/engines/engine[0]/n2") or 0, getprop("/engines/engine[1]/n2") or 0,
      getprop("/fdm/jsbsim/fcs/burner-pos-0") or 0, getprop("/fdm/jsbsim/fcs/burner-pos-1") or 0,
      getprop("/engines/engine[0]/augmentation") or 0, getprop("/engines/engine[0]/thrust_lb") or 0,
      getprop("/sim/cosmic/sonic/silent") or 0, getprop("/sim/cosmic/sonic/eye-c") or 0, getprop("/sim/current-view/heading-offset-deg") or 0,
      getprop("/sim/cosmic/sonic/boom") or 0, getprop("/sim/cosmic/sonic/booms") or 0,
      getprop("/sim/cosmic/sonic/boom-vol") or 0, getprop("/sim/hud/current-path") or "");
  });
  seq.start();
}, 0, 0);
NASEOF
H=/tmp/fgcheck-home; rm -rf $H; mkdir -p $H
t0=$SECONDS
FGFS_MGA_CONF=/tmp/fgfs-mga-cockpit.conf timeout 125 fgfs-mga f22-cosmic fast --airport KEZM --no-addons --no-photoscenery \
  --no-terrasync --input off --no-ffb --no-memprotect --no-tune --window 1280x720 --disable-sound \
  -- --in-air --altitude=3000 --mach=1.2 --heading=270 $F22TEST_EXTRA --prop:/sim/paths/screenshot-dir=$OUT > $OUT/run.log 2>&1 &
while [ $((SECONDS - t0)) -lt 118 ]; do sleep 1; done
pkill -x fgfs; sleep 3; pkill -9 -x fgfs; sleep 2
cp /tmp/f22test-nas.bak "$NAS"
rm -rf /tmp/fgcheck-home
echo "done after $((SECONDS - t0)) s" >> $OUT/status; echo DONE >> $OUT/status
