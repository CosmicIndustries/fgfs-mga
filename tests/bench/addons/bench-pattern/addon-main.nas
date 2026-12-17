# bench-pattern: test-only add-on for the cloud FlightGear test bench (fgfs-mga, GPL-2.0-or-later).
# Flies one left-hand traffic pattern from the start runway and records it, then quits FlightGear.
#   takeoff -> climb at Vy -> crosswind at 700 ft AGL -> downwind at pattern altitude (1000 ft AGL)
#   -> base 45 degrees past the threshold -> final on a 3 degree path -> flare -> rollout -> stop
# Speeds default to the PA-28-161 Warrior book numbers and can be set with --prop:/sim/bench/...
# It flies the aircraft with its normal controls only (stick, rudder, throttle, flaps, brakes): it
# never touches FlightGear's world, the FDM's state or the aircraft's files.
# Writes $FG_HOME/Export/bench/<run>.csv (one row per frame) and <run>-summary.xml.

var main = func(addon) {
    var B = props.globals.getNode("/sim/bench", 1);
    var num = func(p, d) { var v = getprop(p); return v == nil ? d : v; };
    var cfg = func(n, d) { var v = B.getValue(n); if (v == nil) { B.setValue(n, d); return d; } return v; };
    var clamp = func(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v); };
    var wrap = func(d) { while (d > 180) d -= 360; while (d < -180) d += 360; return d; };

    var VR = cfg("vr-kt", 55);           # rotate
    var VY = cfg("vy-kt", 79);           # best rate of climb
    var VDOWN = cfg("downwind-kt", 90);  # downwind
    var VBASE = cfg("base-kt", 80);
    var VAPP = cfg("approach-kt", 70);   # final, full flaps
    var TPA = cfg("pattern-agl-ft", 1000);
    var XWIND_AGL = cfg("crosswind-turn-agl-ft", 700);
    var OFFSET_M = cfg("downwind-offset-m", 1480);   # about 0.8 nm
    var AIM_M = cfg("aim-point-m", 300);             # glidepath aim point past the threshold
    var GS_DEG = cfg("glidepath-deg", 3);
    var TIMEOUT = cfg("timeout-sec", 1200);
    var PREFIX = cfg("run-name", "pattern");

    var phase = "wait";
    var tPhase = 0;
    var t0 = nil;
    var tLast = nil;
    var elevI = 0;
    var thrI = 0;
    var thr = nil;
    var rwy = nil;
    var fieldFt = 0;
    var airborne = 0;
    var td = nil;
    var maxAgl = 0;
    var csv = nil;
    var rows = 0;
    var path = getprop("/sim/fg-home") ~ "/Export/bench/" ~ PREFIX ~ ".csv";

    var go = func(p) {
        phase = p;
        tPhase = num("/sim/time/elapsed-sec", 0);
        B.setValue("phase", p);
        logprint(LOG_ALERT, "bench-pattern: phase ", p, " at t=", sprintf("%.1f", tPhase - (t0 == nil ? 0 : t0)));
    };
    var anyWow = func {
        for (var i = 0; i < 4; i += 1) if (num("/gear/gear[" ~ i ~ "]/wow", 0)) return 1;
        return 0;
    };
    var throttle = func(v) {
        thr = clamp(v, 0, 1);
        setprop("/controls/engines/engine[0]/throttle", thr);
    };
    var flaps = func(v) { setprop("/controls/flight/flaps", v); };

    # pitch attitude hold with an integrator standing in for trim
    var pitchTo = func(target, dt) {
        var e = target - num("/orientation/pitch-deg", 0);
        var q = num("/orientation/pitch-rate-degps", 0);
        elevI = clamp(elevI - 0.012 * e * dt, -0.5, 0.5);
        setprop("/controls/flight/elevator", clamp(-0.05 * e + 0.02 * q + elevI, -1, 1));
    };
    var rollTo = func(target) {
        var e = target - num("/orientation/roll-deg", 0);
        var p = num("/orientation/roll-rate-degps", 0);
        setprop("/controls/flight/aileron", clamp(0.035 * e - 0.012 * p, -1, 1));
    };
    var headingTo = func(hdg, maxBank) {
        rollTo(clamp(0.9 * wrap(hdg - num("/orientation/heading-deg", 0)), -maxBank, maxBank));
    };
    var steerTo = func(hdg) {   # on the ground: rudder and nosewheel
        var d = wrap(hdg - num("/orientation/heading-deg", 0));
        setprop("/controls/flight/rudder", clamp(0.08 * d - 0.03 * num("/orientation/yaw-rate-degps", 0), -1, 1));
    };
    # along-track (from the threshold, positive down the runway) and cross-track (positive right) metres
    var geom = func {
        var thrC = geo.Coord.new().set_latlon(rwy.lat, rwy.lon);
        var ac = geo.aircraft_position();
        var d = thrC.distance_to(ac);
        if (d < 0.5) return [0, 0];
        var rel = (thrC.course_to(ac) - rwy.heading) * D2R;
        return [d * math.cos(rel), d * math.sin(rel)];
    };
    var speedPitch = func(vTarget, base, lo, hi) {
        # pitch for airspeed: faster than wanted -> pitch up
        return clamp(base + 0.6 * (num("/velocities/airspeed-kt", 0) - vTarget), lo, hi);
    };

    var write = func(g) {
        if (csv == nil) return;
        var t = num("/sim/time/elapsed-sec", 0) - t0;
        io.write(csv, sprintf("%.2f,%s,%.7f,%.7f,%.1f,%.1f,%.1f,%.1f,%.1f,%.2f,%.2f,%.0f,%.3f,%.2f,%.0f,%.0f,%d,%.0f\n",
            t, phase, num("/position/latitude-deg", 0), num("/position/longitude-deg", 0),
            num("/position/altitude-ft", 0), num("/position/altitude-agl-ft", 0),
            num("/velocities/airspeed-kt", 0), num("/velocities/groundspeed-kt", 0),
            num("/orientation/heading-deg", 0), num("/orientation/pitch-deg", 0), num("/orientation/roll-deg", 0),
            num("/velocities/vertical-speed-fps", 0) * 60, thr == nil ? 0 : thr,
            num("/surface-positions/flap-pos-norm", num("/controls/flight/flaps", 0)),
            g[0], g[1], anyWow(), num("/engines/engine[0]/rpm", 0)));
        rows += 1;
    };

    var finish = func(result) {
        B.setValue("result", result);
        B.setValue("rows", rows);
        B.setValue("max-agl-ft", maxAgl);
        B.setValue("flight-sec", num("/sim/time/elapsed-sec", 0) - (t0 == nil ? 0 : t0));
        if (csv != nil) { io.close(csv); csv = nil; }
        io.write_properties(getprop("/sim/fg-home") ~ "/Export/bench/" ~ PREFIX ~ "-summary.xml", B);
        logprint(LOG_ALERT, "bench-pattern: ", result, ", ", rows, " rows in ", path);
        fgcommand("exit");
    };

    var tick = func {
        var t = num("/sim/time/elapsed-sec", 0);
        if (t0 == nil) { t0 = t; tLast = t; }
        var dt = clamp(t - tLast, 0.001, 0.5);
        tLast = t;
        if (t - t0 > TIMEOUT) { go("timeout"); finish("timeout"); return; }
        var ias = num("/velocities/airspeed-kt", 0);
        var agl = num("/position/altitude-agl-ft", 0);
        var alt = num("/position/altitude-ft", 0);
        var gs = num("/velocities/groundspeed-kt", 0);
        var wow = anyWow();
        var since = t - tPhase;

        if (phase == "wait") {
            if (t - t0 < 2) return;
            var id = getprop("/sim/presets/airport-id");
            var rid = getprop("/sim/presets/runway");
            var apt = airportinfo(id);
            if (apt == nil or rid == nil or rid == "" or !contains(apt.runways, rid)) {
                logprint(LOG_ALERT, "bench-pattern: start with --airport and --runway (got ", id, " ", rid, ")");
                finish("no-runway"); return;
            }
            rwy = apt.runways[rid];
            fieldFt = apt.elevation * M2FT;
            B.setValue("airport", id); B.setValue("runway", rid);
            B.setValue("runway-heading-deg", rwy.heading); B.setValue("field-elevation-ft", fieldFt);
            csv = io.open(path, "w");
            io.write(csv, "t_s,phase,lat_deg,lon_deg,alt_ft,agl_ft,ias_kt,gs_kt,hdg_deg,pitch_deg,roll_deg,vs_fpm,throttle,flaps,along_m,cross_m,wow,rpm\n");
            setprop("/controls/gear/brake-parking", 1);
            setprop("/controls/engines/engine[0]/mixture", 1);
            setprop("/controls/engines/engine[0]/magnetos", 3);
            setprop("/controls/engines/engine[0]/fuel-pump", 1);
            throttle(0.15);
            flaps(0);
            go("start");
            return;
        }
        var g = geom();
        write(g);
        if (agl > maxAgl) maxAgl = agl;

        if (phase == "start") {
            # the normal start: master and alternator on, fuel pump on, prime, key to START, then BOTH.
            # Aircraft with a magneto key (the PA28's magnetos-switch, 4 = start) use it; others get starter.
            var rpm = num("/engines/engine[0]/rpm", 0);
            var cranking = (rpm < 500 and since > 2 and since < 8);
            setprop("/controls/electrical/switches/battery", 1);
            setprop("/controls/electrical/switches/alternator", 1);
            setprop("/controls/fuel/switches/pump", 1);
            setprop("/controls/engines/engine[0]/primer-pump", since < 2 ? 1 : 0);
            if (getprop("/controls/engines/engine[0]/magnetos-switch") != nil)
                setprop("/controls/engines/engine[0]/magnetos-switch", cranking ? 4 : 3);
            setprop("/controls/engines/engine[0]/starter", cranking ? 1 : 0);
            if (since > 8 and rpm < 500) {
                # the start sequence is not what this test is about: let JSBSim run the engine
                setprop("/fdm/jsbsim/propulsion/set-running", 0);
                logprint(LOG_ALERT, "bench-pattern: engine not running after 8 s (rpm ", rpm, "), told JSBSim to run it");
                tPhase = t;
            }
            if (rpm > 500 and since > 3) {
                setprop("/controls/engines/engine[0]/starter", 0);
                setprop("/controls/gear/brake-parking", 0);
                go("takeoff-roll");
            }
            return;
        }
        if (phase == "takeoff-roll") {
            throttle(since / 3);
            rollTo(0);
            steerTo(rwy.heading - clamp(0.1 * g[1], -10, 10));
            setprop("/controls/flight/elevator", 0);
            if (ias >= VR) go("rotate");
        } elsif (phase == "rotate") {
            throttle(1);
            rollTo(0);
            if (wow) steerTo(rwy.heading); else setprop("/controls/flight/rudder", 0);
            pitchTo(8, dt);
            if (!wow and agl > 20) { airborne = 1; go("climb"); }
            if (since > 20) { finish("no-liftoff"); return; }
        } elsif (phase == "climb") {
            throttle(1);
            setprop("/controls/flight/rudder", 0);
            headingTo(rwy.heading - clamp(0.03 * g[1], -20, 20), 10);
            pitchTo(speedPitch(VY, 7, 0, 12), dt);
            if (agl >= XWIND_AGL) go("crosswind");
        } elsif (phase == "crosswind") {
            throttle(alt < fieldFt + TPA - 50 ? 1 : 0.65);
            headingTo(rwy.heading - 90, 20);
            if (alt < fieldFt + TPA - 50) pitchTo(speedPitch(VY, 7, 0, 12), dt);
            else pitchTo(clamp(1 + 0.02 * (fieldFt + TPA - alt), -4, 7), dt);
            if (g[1] <= -OFFSET_M + 450) go("downwind");
        } elsif (phase == "downwind") {
            # left traffic: hold the downwind track OFFSET_M left of the centreline at pattern altitude
            var hdg = rwy.heading + 180 + clamp(0.03 * (g[1] + OFFSET_M), -25, 25);
            headingTo(hdg, 20);
            var altErr = fieldFt + TPA - alt;
            pitchTo(clamp(1 + 0.03 * altErr - 0.004 * num("/velocities/vertical-speed-fps", 0) * 60, -4, 7), dt);
            thrI = clamp(thrI + 0.004 * (VDOWN - ias) * dt, -0.3, 0.3);
            throttle(0.62 + 0.03 * (VDOWN - ias) + thrI);
            if (g[0] <= 0) { flaps(0.25); go("downwind-abeam"); }
        } elsif (phase == "downwind-abeam") {
            # abeam the threshold: power back, first notch of flaps, start down at about 500 fpm
            var hdg = rwy.heading + 180 + clamp(0.02 * (g[1] + OFFSET_M), -25, 25);
            headingTo(hdg, 20);
            throttle(0.38);
            pitchTo(speedPitch(VBASE, 0, -6, 6), dt);
            if (g[0] <= -OFFSET_M) { flaps(0.625); go("base"); }
        } elsif (phase == "base") {
            headingTo(rwy.heading + 90, 22);
            throttle(0.33);
            pitchTo(speedPitch(VBASE, -1, -7, 6), dt);
            if (g[1] >= -380) { flaps(1); thrI = 0; go("final"); }
        } elsif (phase == "final") {
            # pitch for speed, power for the 3 degree path to the aim point
            headingTo(rwy.heading - clamp(0.12 * g[1], -25, 25), 20);
            var pathFt = (AIM_M - g[0]) * math.tan(GS_DEG * D2R) * M2FT;
            var pathErr = pathFt - agl;   # >0: below the path
            thrI = clamp(thrI + 0.0015 * pathErr * dt, -0.3, 0.4);
            throttle(0.32 + 0.006 * pathErr + thrI);
            pitchTo(speedPitch(VAPP, -2, -8, 6), dt);
            if (agl < 15) go("flare");
        } elsif (phase == "flare") {
            throttle(0);
            headingTo(rwy.heading - clamp(0.12 * g[1], -8, 8), 5);
            pitchTo(clamp(7 - 0.4 * agl, 1, 7), dt);
            if (wow) {
                td = {t: t - t0, sink: num("/velocities/vertical-speed-fps", 0) * 60, ias: ias, along: g[0], cross: g[1]};
                B.setValue("touchdown/t-sec", td.t);
                B.setValue("touchdown/sink-fpm", td.sink);
                B.setValue("touchdown/ias-kt", td.ias);
                B.setValue("touchdown/along-m", td.along);
                B.setValue("touchdown/cross-m", td.cross);
                go("rollout");
            }
            if (since > 30) { finish("no-touchdown"); return; }
        } elsif (phase == "rollout") {
            throttle(0);
            rollTo(0);
            steerTo(rwy.heading - clamp(0.1 * g[1], -10, 10));
            setprop("/controls/flight/elevator", -0.3);
            var br = (since > 2 and gs < 50) ? 0.7 : 0;
            setprop("/controls/gear/brake-left", br);
            setprop("/controls/gear/brake-right", br);
            if (gs < 1) { setprop("/controls/gear/brake-parking", 1); go("stopped"); }
        } elsif (phase == "stopped") {
            if (since > 2) {
                B.setValue("stop/along-m", g[0]);
                B.setValue("stop/cross-m", g[1]);
                finish(airborne ? "pattern-complete" : "never-airborne");
            }
        }
    };
    var timer = maketimer(0, tick);
    timer.simulatedTime = 1;
    setlistener("/sim/signals/fdm-initialized", func(n) {
        if (n.getBoolValue() and !timer.isRunning) timer.start();
    }, 1, 0);
};
