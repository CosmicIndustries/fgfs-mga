# Test-only add-on: flies one circuit in the default c172p so the mga-fdlas recorder can be
# checked end to end in a headless FlightGear. Never installed by install.sh.
# Ground roll, rotate at 55 KIAS, climb to 300 ft AGL, glide back down, flare, brake to a stop,
# then quit. Writes driver notes to $FG_HOME/Export/fdlas-test-driver.xml. GPL-2.0-or-later.

var main = func(addon) {
    var phase = "wait";
    var t0 = nil;
    var hdg0 = nil;
    var stopAt = nil;
    var runSince = nil;
    var startedAt = 0;
    var rollT0 = 0;
    var log = props.globals.getNode("/sim/fdlas-test", 1);
    var clamp = func(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); };
    var set = func(p, v) { setprop(p, v); };
    var pitchTo = func(target) {
        var e = target - (getprop("/orientation/pitch-deg") or 0);
        var q = getprop("/orientation/pitch-rate-degps") or 0;
        set("/controls/flight/elevator", clamp(-0.06 * e + 0.03 * q, -1, 1));
    };
    var wingsLevel = func {
        var r = getprop("/orientation/roll-deg") or 0;
        var p = getprop("/orientation/roll-rate-degps") or 0;
        set("/controls/flight/aileron", clamp(-0.04 * r - 0.02 * p, -1, 1));
    };
    var steer = func {
        var d = hdg0 - (getprop("/orientation/heading-deg") or 0);
        while (d > 180) d -= 360;
        while (d < -180) d += 360;
        set("/controls/flight/rudder", clamp(0.08 * d - 0.02 * (getprop("/orientation/yaw-rate-degps") or 0), -1, 1));
    };
    var go = func(p) { phase = p; log.setValue("phase", p); logprint(LOG_ALERT, "fdlas-test: phase ", p, " at t=", getprop("/sim/time/elapsed-sec")); };

    var tick = func {
        var t = getprop("/sim/time/elapsed-sec") or 0;
        var ias = getprop("/velocities/airspeed-kt") or 0;
        var agl = getprop("/position/altitude-agl-ft") or 0;
        var wow = getprop("/gear/gear[1]/wow") or getprop("/gear/gear[2]/wow");
        var gs = getprop("/velocities/groundspeed-kt") or 0;
        if (t0 == nil) t0 = t;
        if (t - t0 > 420) { go("timeout"); fgcommand("exit"); return; }
        if (phase == "wait") {
            if (t - t0 > 3) {
                c172p.autostart(0);
                startedAt = t;
                go("starting");
            }
            return;
        }
        if (phase == "starting") {
            var rpm = getprop("/engines/active-engine/rpm") or 0;
            if (rpm > 600) {
                if (runSince == nil) runSince = t;
            } else runSince = nil;
            if (runSince != nil and t - runSince > 3) {
                hdg0 = getprop("/orientation/heading-deg");
                set("/controls/gear/brake-parking", 0);
                set("/controls/flight/flaps", 0);
                rollT0 = t;
                go("roll");
            } elsif (t - startedAt > 12) {
                startedAt = t;
                # the start sequence isn't what this test is about: let JSBSim run the engine
                set("/fdm/jsbsim/propulsion/set-running", 0);
                logprint(LOG_ALERT, "fdlas-test: engine not running (rpm ", rpm, "), told JSBSim to run it");
            }
            return;
        }
        wingsLevel();
        if (phase == "roll" or phase == "rotate") {
            # open the throttle over 4 s; an instant full throttle stalls the c172p engine
            set("/controls/engines/current-engine/throttle", clamp((t - rollT0) / 4, 0.2, 1));
            if ((getprop("/engines/active-engine/rpm") or 0) < 300) set("/fdm/jsbsim/propulsion/set-running", 0);
        }
        if (phase == "roll") {
            steer();
            set("/controls/flight/elevator", 0);
            if (ias >= 55) go("rotate");
        } elsif (phase == "rotate" or phase == "climb") {
            if (wow) steer(); else set("/controls/flight/rudder", 0);
            pitchTo(8);
            if (!wow and phase == "rotate") go("climb");
            if (agl > 300) go("descend");
        } elsif (phase == "descend") {
            # power-on approach at about 62 KIAS with flaps 20: pitch chases airspeed
            set("/controls/flight/rudder", 0);
            set("/controls/flight/flaps", 0.66);
            set("/controls/engines/current-engine/throttle", 0.25);
            pitchTo(clamp(0.5 * (ias - 62), -6, 4));
            if (agl < 15) go("flare");
        } elsif (phase == "flare") {
            set("/controls/engines/current-engine/throttle", 0);
            pitchTo(clamp(7 - 0.4 * agl, 0, 7));
            if (wow) go("rollout");
        } elsif (phase == "rollout") {
            steer();
            set("/controls/flight/elevator", -0.1);
            if ((getprop("/gear/gear[0]/wow") or 0) and gs < 45) {
                set("/controls/gear/brake-left", 0.6);
                set("/controls/gear/brake-right", 0.6);
            }
            if (gs < 2) { go("stopped"); stopAt = t; }
        } elsif (phase == "stopped") {
            if (t - stopAt > 3) {
                io.write_properties(getprop("/sim/fg-home") ~ "/Export/fdlas-test-driver.xml",
                                    props.globals.getNode("/sim/fdlas"));
                go("done");
                fgcommand("exit");
            }
        }
    };
    var timer = maketimer(0.02, tick);
    setlistener("/sim/signals/fdm-initialized", func(n) {
        if (n.getBoolValue()) {
            timer.start();
            if (contains(globals, "mgaFdlas")) mgaFdlas.show();
        }
    }, 1, 0);
};
