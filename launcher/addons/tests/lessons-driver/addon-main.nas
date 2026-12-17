# Test-only add-on: flies the c172p through an mga-lessons lesson in a headless FlightGear so the
# lesson engine can be checked end to end. Never installed by install.sh. GPL-2.0-or-later.
#
# /sim/lessons-test/mode:
#   good     a left pattern flown to the lesson's numbers (Vy 79, 1,000 ft AGL, 70 KIAS final,
#            touchdown just past the aim point)
#   sloppy   the same pattern flown 250 ft high on downwind, 85 KIAS on final, landing long
#   hold     starts in the air; holds altitude and heading for the (shortened) drill, with a slow
#            climb drift built in so the coach has something to say
# The driver never reads the lesson engine's numbers to fly; it works out the pattern itself from
# the runway it starts on. When the lesson has finished it saves /sim/mga-lessons and
# /sim/lessons-test to $FG_HOME/Export/lessons-test-driver.xml and quits.

var main = func(addon) {
    var log = props.globals.getNode("/sim/lessons-test", 1);
    var mode = log.getValue("mode") or "good";
    var phase = "wait";
    var t0 = nil; var runSince = nil; var startedAt = 0; var rollT0 = 0; var doneT = nil;
    var rw = nil;          # {thr: Coord, hdg, len, field}
    var sgn = -1;          # left traffic
    var M2FT = 3.2808399; var NM = 1852;
    var clamp = func(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); };
    var n180 = func(a) { while (a > 180) a -= 360; while (a <= -180) a += 360; return a; };
    var set = setprop;
    var go = func(p) { phase = p; log.setValue("phase", p); logprint(LOG_ALERT, "lessons-test: phase ", p, " at t=", getprop("/sim/time/elapsed-sec")); };

    # Report what the coach key is bound to once FlightGear has merged the add-on keys.
    var k = props.globals.getNode("/input/keyboard/key[4]");
    var kb = k != nil ? k.getNode("binding") : nil;
    logprint(LOG_ALERT, "lessons-test: key4 name=", k != nil ? k.getValue("name") : "none",
             " command=", kb != nil ? kb.getValue("command") : "none",
             " script=", kb != nil ? (kb.getValue("script") or "") : "");

    var rollTo = func(target) {
        var e = target - (getprop("/orientation/roll-deg") or 0);
        set("/controls/flight/aileron", clamp(0.04 * e - 0.015 * (getprop("/orientation/roll-rate-degps") or 0), -0.6, 0.6));
    };
    var pitchTo = func(target) {
        var e = target - (getprop("/orientation/pitch-deg") or 0);
        set("/controls/flight/elevator", clamp(-0.07 * e + 0.03 * (getprop("/orientation/pitch-rate-degps") or 0), -1, 1));
    };
    var hdgTo = func(target, maxBank = 20) { rollTo(clamp(1.2 * n180(target - (getprop("/orientation/heading-deg") or 0)), -maxBank, maxBank)); };
    var trackTo = func(target, maxBank = 20) {
        var vn = getprop("/velocities/speed-north-fps") or 0; var ve = getprop("/velocities/speed-east-fps") or 0;
        rollTo(clamp(1.2 * n180(target - math.atan2(ve, vn) * 180 / math.pi), -maxBank, maxBank));
    };
    var ball = func { set("/controls/flight/rudder", 0); };
    var xy = func {
        var p = geo.aircraft_position();
        var d = rw.thr.distance_to(p);
        var rel = (rw.thr.course_to(p) - rw.hdg) * math.pi / 180;
        return [d * math.cos(rel), d * math.sin(rel)];
    };
    var ias = func { return getprop("/velocities/airspeed-kt") or 0; };
    var above = func { return (getprop("/position/altitude-ft") or 0) - rw.field; };
    # speed by pitch (climb, descent)
    var trimP = 0; var lastSp = nil;
    var speedByPitch = func(kt, base) {
        var t = getprop("/sim/time/elapsed-sec") or 0;
        if (lastSp != nil and t - lastSp < 0.5) trimP = clamp(trimP + 0.02 * (ias() - kt) * (t - lastSp), -6, 6);
        else trimP = 0;
        lastSp = t;
        pitchTo(clamp(base + trimP + 0.5 * (ias() - kt), -8, 12));
    };
    # altitude by pitch, speed by throttle (level flight)
    var level = func(altAbove, kt) {
        var e = altAbove - above();
        var vs = (getprop("/velocities/vertical-speed-fps") or 0) * 60;
        pitchTo(clamp(2 + 0.02 * e - 0.004 * vs, -5, 8));
        set("/controls/engines/current-engine/throttle", clamp(0.6 + 0.04 * (kt - ias()), 0.2, 1));
    };
    # glide path by pitch (vertical speed), airspeed by throttle: how the approach is flown
    var pT = 0; var thrI = 0.35; var lastPh = nil;
    var pathHold = func(targetAbove, kt) {
        var t = getprop("/sim/time/elapsed-sec") or 0;
        var dt = lastPh == nil ? 0 : clamp(t - lastPh, 0, 0.2);
        lastPh = t;
        var gsFpm = (getprop("/velocities/groundspeed-kt") or 0) * 101.27;
        var vs = (getprop("/velocities/vertical-speed-fps") or 0) * 60;
        var vsDes = -gsFpm * 0.0524 + clamp(4 * (targetAbove - above()), -400, 400);
        pT = clamp(pT + 0.004 * (vsDes - vs) * dt, -8, 10);
        pitchTo(clamp(pT + 0.004 * (vsDes - vs), -8, 10));
        thrI = clamp(thrI + 0.02 * (kt - ias()) * dt, 0.05, 0.9);
        set("/controls/engines/current-engine/throttle", clamp(thrI + 0.03 * (kt - ias()), 0.0, 1));
    };
    var tpa = 1000; var aim = 1000 / M2FT;
    var dwHigh = mode == "sloppy" ? 250 : 0;
    var finKt = mode == "sloppy" ? 85 : 70;
    # where the driver's 3-deg path meets the runway, relative to the aim point: its flare floats
    # about 950 ft, so the good pattern aims short to touch down a little past the aim point
    var aimShift = mode == "sloppy" ? 1100 / M2FT : -750 / M2FT;

    var tick = func {
        var t = getprop("/sim/time/elapsed-sec") or 0;
        if (t0 == nil) t0 = t;
        if (t - t0 > 1500) { go("timeout"); finishTest(); return; }
        var wow = getprop("/gear/gear[1]/wow") or getprop("/gear/gear[2]/wow");
        var gs = getprop("/velocities/groundspeed-kt") or 0;

        if (phase == "wait") {
            if (t - t0 > 3) {
                if (mode == "hold") { go("hold"); pT = getprop("/orientation/pitch-deg") or 0; thrI = 0.7; return; }
                c172p.autostart(0);
                startedAt = t;
                go("starting");
            }
            return;
        }
        if (phase == "hold") {
            # hold the starting altitude with a built-in slow climb for the first half, wings level
            if (log.getValue("alt0") == nil) { log.setValue("alt0", getprop("/position/altitude-ft")); log.setValue("hdg0", getprop("/orientation/heading-deg")); }
            var el = t - t0;
            if (t - (log.getValue("trace-t") or 0) >= 2) {
                log.setValue("trace-t", t);
                logprint(LOG_ALERT, sprintf("lessons-test: trace t=%.0f alt=%.0f target=%.0f ias=%.0f vs=%.0f pitch=%.1f elev=%.2f thr=%.2f rpm=%.0f",
                         t, getprop("/position/altitude-ft") or 0, (log.getValue("alt0") or 0) + 150 * (clamp(el, 25, 75) - 25) / 60, ias(),
                         (getprop("/velocities/vertical-speed-fps") or 0) * 60, getprop("/orientation/pitch-deg") or 0,
                         getprop("/controls/flight/elevator") or 0, getprop("/controls/engines/current-engine/throttle") or 0,
                         getprop("/engines/active-engine/rpm") or 0));
            }
            # level for 20 s, start the lesson through its start property, then climb 150 fpm
            # from 25 s to 75 s and stay at that new altitude
            if (el >= 20 and !log.getValue("started")) { log.setBoolValue("started", 1); setprop("/sim/mga-lessons/start", "straight-and-level"); }
            var drift = 150 * (clamp(el, 25, 75) - 25) / 60;
            # altitude by pitch through a vertical-speed loop with an integrator, speed by throttle
            var e = log.getValue("alt0") + drift - (getprop("/position/altitude-ft") or 0);
            var vs = (getprop("/velocities/vertical-speed-fps") or 0) * 60;
            var vsDes = (el >= 25 and el < 75 ? 150 : 0) + clamp(3 * e, -400, 400);
            var dt2 = 0.02;
            pT = clamp(pT + 0.004 * (vsDes - vs) * dt2, -6, 8);
            pitchTo(clamp(pT + 0.004 * (vsDes - vs), -6, 8));
            hdgTo(log.getValue("hdg0"), 10);
            ball();
            thrI = clamp(thrI + 0.02 * (95 - ias()) * dt2, 0.2, 1);
            set("/controls/engines/current-engine/throttle", clamp(thrI + 0.03 * (95 - ias()), 0.1, 1));
            if ((getprop("/fdm/jsbsim/propulsion/engine/set-running") or 0) == 0 and (getprop("/engines/active-engine/rpm") or 0) < 500)
                set("/fdm/jsbsim/propulsion/set-running", 0);
            if ((getprop("/sim/mga-lessons/last-result/lesson") or "") != "" and doneT == nil) doneT = t;
            if (doneT != nil and t - doneT > 2) finishTest();
            return;
        }
        if (phase == "starting") {
            var rpm = getprop("/engines/active-engine/rpm") or 0;
            if (rpm > 600) { if (runSince == nil) runSince = t; } else runSince = nil;
            if (runSince != nil and t - runSince > 3) {
                var apt = airportinfo();
                var best = nil;
                foreach (var id; keys(apt.runways)) {
                    var r = apt.runways[id];
                    if (math.abs(n180(r.heading - getprop("/orientation/heading-deg"))) < 20) {
                        var c = geo.Coord.new().set_latlon(r.lat, r.lon);
                        var dd = c.distance_to(geo.aircraft_position());
                        if (best == nil or dd < best.d) best = {d: dd, r: r, c: c};
                    }
                }
                rw = {thr: best.c, hdg: best.r.heading, len: best.r.length, field: apt.elevation * M2FT};
                set("/controls/gear/brake-parking", 0);
                set("/controls/flight/flaps", 0);
                rollT0 = t;
                go("roll");
            } elsif (t - startedAt > 12) {
                startedAt = t;
                set("/fdm/jsbsim/propulsion/set-running", 0);
                logprint(LOG_ALERT, "lessons-test: engine not running (rpm ", rpm, "), told JSBSim to run it");
            }
            return;
        }
        var p = xy(); var x = p[0]; var y = p[1];
        if (t - (log.getValue("trace-t") or 0) >= 1) {
            log.setValue("trace-t", t);
            logprint(LOG_ALERT, sprintf("lessons-test: trace t=%.0f x=%.0f y=%.0f above=%.0f ias=%.0f vs=%.0f hdg=%.0f roll=%.0f %s",
                     t, x, y, above(), ias(), (getprop("/velocities/vertical-speed-fps") or 0) * 60,
                     getprop("/orientation/heading-deg") or 0, getprop("/orientation/roll-deg") or 0, phase));
        }
        if (phase == "roll" or phase == "climb" or phase == "crosswind")
            set("/controls/engines/current-engine/throttle", clamp((t - rollT0) / 4, 0.2, 1));
        if ((getprop("/engines/active-engine/rpm") or 0) < 300 and phase != "rollout" and phase != "stopped") set("/fdm/jsbsim/propulsion/set-running", 0);

        if (phase == "roll") {
            rollTo(0);
            set("/controls/flight/rudder", clamp(0.08 * n180(rw.hdg - getprop("/orientation/heading-deg")) - 0.004 * y * 3, -1, 1));
            set("/controls/flight/elevator", ias() > 52 ? -0.25 : 0);
            if (!wow and (getprop("/position/altitude-agl-ft") or 0) > 8) go("climb");
        } elsif (phase == "climb") {
            set("/controls/flight/rudder", 0);
            if (above() < tpa - 30) speedByPitch(79, 7); else level(tpa, 85);
            trackTo(rw.hdg - 0.5 * clamp(y / 10, -10, 10), 10);
            if (above() > tpa - 250 and x > rw.len + 0.6 * 1609) go("crosswind");
        } elsif (phase == "crosswind") {
            ball();
            if (above() < tpa - 30) speedByPitch(79, 7); else level(tpa, 90);
            trackTo(rw.hdg + sgn * 90);
            if (math.abs(y) > 0.8 * NM) go("downwind");
        } elsif (phase == "downwind") {
            ball();
            level(tpa + dwHigh, 90);
            trackTo(rw.hdg + 180 + sgn * clamp(0.02 * (math.abs(y) - 0.8 * NM), -25, 25));
            if (x < aim) go("descend");
        } elsif (phase == "descend") {
            ball();
            set("/controls/flight/flaps", 0.33);
            set("/controls/engines/current-engine/throttle", 0.45);
            speedByPitch(80, -2);
            trackTo(rw.hdg + 180);
            if (x < -0.7 * NM) { pT = getprop("/orientation/pitch-deg") or 0; thrI = 0.4; go("base"); }
        } elsif (phase == "base") {
            ball();
            set("/controls/flight/flaps", 0.66);
            pathHold((aim + aimShift - x) * math.tan(3 * math.pi / 180) * M2FT, 75);
            trackTo(rw.hdg - sgn * 90);
            if (math.abs(y) < 480) go("final");
        } elsif (phase == "final") {
            ball();
            set("/controls/flight/flaps", mode == "sloppy" ? 0.33 : 1.0);
            # glide path to the aim point (3 deg), pitch for speed, power for path
            pathHold((aim + aimShift - x) * math.tan(3 * math.pi / 180) * M2FT, finKt);
            trackTo(rw.hdg - clamp(y * 0.06, -35, 35), 20);
            if ((getprop("/position/altitude-agl-ft") or 0) < 15) go("flare");
        } elsif (phase == "flare") {
            set("/controls/engines/current-engine/throttle", 0);
            pitchTo(clamp(7 - 0.4 * (getprop("/position/altitude-agl-ft") or 0), 0, 7));
            trackTo(rw.hdg - clamp(y * 0.15, -10, 10), 5);
            if (wow) go("rollout");
        } elsif (phase == "rollout") {
            rollTo(0);
            set("/controls/flight/rudder", clamp(0.08 * n180(rw.hdg - getprop("/orientation/heading-deg")), -1, 1));
            set("/controls/flight/elevator", -0.1);
            if ((getprop("/gear/gear[0]/wow") or 0) and gs < 45) { set("/controls/gear/brake-left", 0.6); set("/controls/gear/brake-right", 0.6); }
            if (gs < 2) { go("stopped"); doneT = t; }
        } elsif (phase == "stopped") {
            if ((getprop("/sim/mga-lessons/last-result/lesson") or "") != "" or t - doneT > 20) finishTest();
        }
    };
    var finishTest = func {
        io.write_properties(getprop("/sim/fg-home") ~ "/Export/lessons-test-driver.xml", props.globals.getNode("/sim"));
        go("done");
        fgcommand("exit");
    };
    var timer = maketimer(0.02, func {
        var err = [];
        call(tick, [], nil, nil, err);
        if (size(err)) { logprint(LOG_ALERT, "lessons-test: driver error: ", err[0], " line ", err[2] or "?"); timer.stop(); fgcommand("exit"); }
    });
    setlistener("/sim/signals/fdm-initialized", func(n) {
        if (n.getBoolValue()) { timer.start(); if (contains(globals, "mgaLessons")) mgaLessons.show(); }
    }, 1, 0);
};
