# Test-only (fgfs-mga, GPL-2.0-or-later): loads a two-airport route, opens mga-efb and steps through its pages,
# logging "EFBCHECK page N NAME draws D" so screenshots can be taken from outside, then "EFBCHECK done".
var main = func(addon) {
  var step = 0;
  var t = maketimer(6, func {
    step += 1;
    if (step == 1) {
      var dep = getprop("/test/efb-dep"); var dst = getprop("/test/efb-dest");
      if (dep != nil) {
        setprop("/autopilot/route-manager/departure/airport", dep);
        setprop("/autopilot/route-manager/destination/airport", dst);
        fgcommand("activate-flightplan", props.Node.new({"activate": 1}));
      }
      # bench screenshots only: close the start-up dialogs named in /test/close-dialogs (space-separated)
      foreach (var d; split(" ", getprop("/test/close-dialogs") or ""))
        if (size(d)) fgcommand("dialog-close", props.Node.new({"dialog-name": d}));
      mgaEfb.open();
      print("EFBCHECK open");
      return;
    }
    var p = step - 2;
    if (p < 7) {
      mgaEfb.show(p);
      print(sprintf("EFBCHECK page %d %s draws %d", p, getprop("/sim/mga-efb/page"), getprop("/sim/mga-efb/draws") or 0));
    } elsif (p == 7 and contains(mgaEfb, "calcFromSim")) {
      # FROM SIM on the WIND + FUEL sub-page, as a pilot would tap it (2026-12-23)
      mgaEfb.calcSub(0);
      mgaEfb.calcFromSim();
      var v0 = mgaEfb.calcValues(); var s0 = mgaEfb.calcSources() or {};
      print(sprintf("EFBCHECK fromsim crs %s (%s) tas %s (%s) ff %s (%s) wind %s/%s", v0.crs, s0["crs"], v0.tas, s0["tas"], v0.ff, s0["ff"], v0.wdir, v0.wspd));
    } elsif (p < 10) {
      mgaEfb.calcSub(p - 7);
      var v = mgaEfb.calcValues();
      print(sprintf("EFBCHECK e6b sub %d crs %s tas %s wind %s/%s pa %s oat %s draws %d", p - 7, v.crs, v.tas, v.wdir, v.wspd, v.pa, v.oat,
                    getprop("/sim/mga-efb/draws") or 0));
    } else {
      print("EFBCHECK done");
      t.stop();
    }
  });
  setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) t.start(); }, 1, 0);
};
