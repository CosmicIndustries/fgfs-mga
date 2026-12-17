# Test-only: starts both engines through JSBSim, opens the FG1000 MFD in a window at full size and takes
# screenshots, then makes the right engine fail to check that each side is read on its own.
var main = func(addon) {
  var log = func(s) { print("TWINCHECK " ~ s); };
  var step = 0;
  var t = maketimer(5, func {
    step += 1;
    if (step == 2) {
      setprop("/controls/electric/battery-switch", 1);
      setprop("/controls/electric/avionic-switch", 1);
      foreach (var e; [0, 1]) {
        setprop("/controls/engines/engine[" ~ e ~ "]/mixture", 1);
        setprop("/controls/engines/engine[" ~ e ~ "]/throttle", 0.55);
        setprop("/controls/engines/engine[" ~ e ~ "]/propeller-pitch", 1);
        setprop("/controls/engines/engine[" ~ e ~ "]/magnetos", 3);
      }
      setprop("/fdm/jsbsim/propulsion/set-running", -1);
      log("engines set running");
    }
    if (step == 4) {
      if (getprop("/test/gui")) {
        var sys = fg1000.FG1000.getOrCreateInstance();
        sys.displayGUI(2, 1.0);
        log("MFD window open");
      } else {
        setprop("/sim/current-view/field-of-view", 55);
        setprop("/sim/current-view/pitch-offset-deg", -14);
        setprop("/sim/current-view/heading-offset-deg", -22);
        log("cockpit view");
      }
    }
    if (step == 10) { fgcommand("screen-capture"); log("shot both engines"); }
    if (step == 11) {
      # right engine: mixture cut-off, so its RPM, fuel flow and EGT fall while the left engine runs on
      setprop("/controls/engines/engine[1]/mixture", 0);
      log("right mixture cut");
    }
    if (step == 16) {
      fgcommand("screen-capture");
      foreach (var e; [0, 1]) log(sprintf("engine %d rpm %.0f ff %.1f egt %.0f", e,
        getprop("/engines/engine[" ~ e ~ "]/rpm") or 0, getprop("/engines/engine[" ~ e ~ "]/fuel-flow-gph") or 0,
        getprop("/engines/engine[" ~ e ~ "]/egt-degf") or 0));
      log("updates " ~ (getprop("/cosmic/glass/eis-updates") or 0));
      log("done");
    }
  });
  setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) t.start(); }, 1, 0);
};
