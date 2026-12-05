# ft.nas: in-sim flight-test autopilot for the Cosmic fleet POH tests (round 3, 2026-12-05).
# Loaded with --prop:/nasal/cosmic_ft/file=.../ft.nas. Runs every frame, so steering and pitch loops see the
# FDM at frame rate (the telnet link answers once a frame, far too slow for a takeoff roll). ft_probe.py sets
# /cosmic/ft/mode and targets and reads the results back. Modes:
#   off      hands off
#   takeoff  rudder holds /cosmic/ft/hdg, elevator neutral below vr, then holds rotate-pitch; records the
#            ground roll (great-circle distance from the brake release point) and liftoff speed
#   speed    pitch for /cosmic/ft/kias (limits pitch-lo/pitch-hi), wings to hold hdg
#   alt      pitch for /cosmic/ft/alt-ft, wings to hold hdg
#   stall    idle; holds the entry altitude nose-up until it can't; records the lowest IAS before 100 ft lost or 800 fpm
#            sink, and the IAS when /sim/alarms/stall-warning came on
# Power: /cosmic/ft/power-mode none|rpm|mp|thr with power-target (and rpm-target for mp).
var F = "/cosmic/ft/";
var n = props.globals.getNode("/cosmic/ft", 1);
var g = func(p, d = 0) {
    var v = getprop(p);
    if (v == nil) return d;
    if (num(v) != nil) return num(v);
    return v == "true" ? 1 : 0;
};
var clamp = func(x, a, b) { if (x < a) return a; if (x > b) return b; return x; };
var wrap = func(a) { return math.mod(a + 540, 360) - 180; };
# looked up on first use: the FDM's properties may not exist yet when this file loads
var asi = "/velocities/airspeed-kt";
var eng = [0];
var probed = 0;
var probe = func {
    if (getprop("/instrumentation/airspeed-indicator/indicated-speed-kt") != nil)
        asi = "/instrumentation/airspeed-indicator/indicated-speed-kt";
    eng = getprop("/engines/engine[1]/running") != nil ? [0, 1] : [0];
    probed = 1;
    setprop(F ~ "engines", size(eng));
    setprop(F ~ "asi-prop", asi);
};
var st = { trim: 0, si: 0, ai: 0, pi: 0, thr: 0.8, t0: 0, lat0: 0, lon0: 0, v0: 0, a0: 0 };

var setall = func(p, v) { foreach (var e; eng) setprop("/controls/engines/engine[" ~ e ~ "]/" ~ p, v); };

var pitch_to = func(dt, cmd) {
    var th = g("/orientation/pitch-deg");
    var q = g("/orientation/pitch-rate-degps");
    var e = cmd - th;
    st.trim = clamp(st.trim - 0.03 * e * dt, -0.9, 0.9);
    setprop("/controls/flight/elevator", clamp(st.trim - 0.07 * e + 0.025 * q, -1, 1));
};
var wings = func(dt) {
    var bank = clamp(1.5 * wrap(g(F ~ "hdg") - g("/orientation/heading-deg")), -15, 15);
    var phi = g("/orientation/roll-deg");
    var p = g("/orientation/roll-rate-degps");
    setprop("/controls/flight/aileron", clamp(0.05 * (bank - phi) - 0.012 * p, -1, 1));
    setprop("/controls/flight/rudder", 0);
};
var hold_speed = func(dt, v) {
    var e = g(asi) - v;                          # fast -> nose up
    st.si = clamp(st.si + 0.04 * e * dt, -10, 10);
    pitch_to(dt, clamp(g(F ~ "pitch-base", 5) + 0.7 * e + st.si, g(F ~ "pitch-lo", -5), g(F ~ "pitch-hi", 15)));
    wings(dt);
};
var hold_alt = func(dt, alt) {
    var e = alt - g("/position/altitude-ft");
    var vs = g("/velocities/vertical-speed-fps") * 60;
    st.ai = clamp(st.ai + 0.0006 * e * dt, -6, 6);
    pitch_to(dt, clamp(1.0 + 0.01 * e - 0.004 * vs + st.ai, -8, 12));
    wings(dt);
};
var power = func(dt) {
    var m = getprop(F ~ "power-mode") or "none";
    if (m == "none") return;
    var tgt = g(F ~ "power-target");
    if (m == "thr") st.thr = tgt;
    elsif (m == "rpm") st.thr += 0.00012 * (tgt - g("/engines/engine/rpm")) * dt;
    elsif (m == "mp") {
        var mp = getprop("/engines/engine/mp-osi"); if (mp == nil) mp = g("/engines/engine/mp-inhg");
        st.thr += 0.02 * (tgt - mp) * dt;
        setall("propeller-pitch", clamp((g(F ~ "rpm-target", 2400) - 2000) / 700.0, 0, 1));
    }
    st.thr = clamp(st.thr, m == "thr" ? 0 : 0.15, 1.0);
    setall("throttle", st.thr);
};
var dist = func {
    var a = geo.Coord.new().set_latlon(st.lat0, st.lon0);
    var b = geo.Coord.new().set_latlon(g("/position/latitude-deg"), g("/position/longitude-deg"));
    return a.distance_to(b) * 3.28084;
};
var last_mode = "";
var step = func {
    var dt = g("/sim/time/delta-sec");
    if (dt <= 0) return;
    if (!probed and getprop("/sim/signals/fdm-initialized")) probe();
    if (!probed) return;
    var mode = getprop(F ~ "mode") or "off";
    if (mode != last_mode) {                     # entry actions
        last_mode = mode;
        st.si = 0; st.ai = 0;
        if (mode == "takeoff") {
            st.t0 = g("/sim/time/elapsed-sec");
            st.lat0 = g("/position/latitude-deg"); st.lon0 = g("/position/longitude-deg");
            setprop(F ~ "liftoff", 0);
        }
        if (mode == "stall") {
            st.t0 = g("/sim/time/elapsed-sec");
            st.v0 = g(asi);
            st.a0 = g("/position/altitude-ft");
            setprop(F ~ "stall-min", 999); setprop(F ~ "stall-warn", -1); setprop(F ~ "stall-done", 0);
            setprop(F ~ "power-mode", "none"); setall("throttle", 0);
        }
        if (mode == "takeoff" or mode == "speed" or mode == "alt") st.trim = g("/controls/flight/elevator");
    }
    if (mode == "takeoff") {
        var e = wrap(g(F ~ "hdg") - g("/orientation/heading-deg"));
        var r = g("/orientation/yaw-rate-degps");
        setprop("/controls/flight/rudder", clamp(0.10 * e - 0.10 * r, -1, 1));
        var v = g(asi);
        setprop(F ~ "roll-ft", dist());
        setprop(F ~ "roll-s", g("/sim/time/elapsed-sec") - st.t0);
        if (v < g(F ~ "vr")) {
            setprop("/controls/flight/elevator", 0);
            setprop("/controls/flight/aileron", clamp(-0.03 * g("/orientation/roll-deg"), -1, 1));
        } else {
            pitch_to(dt, g(F ~ "rotate-pitch", 8));
            setprop("/controls/flight/aileron", clamp(-0.04 * g("/orientation/roll-deg"), -1, 1));
        }
        var wow = 0;
        for (var i = 0; i < 3; i += 1) wow += g("/gear/gear[" ~ i ~ "]/wow");
        if (!g(F ~ "liftoff") and wow == 0 and g("/position/altitude-agl-ft") > 3) {
            setprop(F ~ "liftoff", 1);
            setprop(F ~ "liftoff-ft", dist());
            setprop(F ~ "liftoff-s", g("/sim/time/elapsed-sec") - st.t0);
            setprop(F ~ "liftoff-kias", v);
        }
    } elsif (mode == "speed") {
        hold_speed(dt, g(F ~ "kias"));
    } elsif (mode == "alt") {
        hold_alt(dt, g(F ~ "alt-ft"));
    } elsif (mode == "stall") {
        var v = g(asi);
        if (!g(F ~ "stall-done")) {
            if (v < g(F ~ "stall-min")) setprop(F ~ "stall-min", v);
            if (g(F ~ "stall-warn") < 0 and g("/sim/alarms/stall-warning")) setprop(F ~ "stall-warn", v);
            # power off, hold the entry altitude with ever more nose-up until the wing can't: the speed bleeds
            # off on its own and the 100 ft loss marks the break (round 3: chasing a falling target speed
            # gave up height long before the stall)
            var ea = st.a0 - g("/position/altitude-ft");
            var vs = g("/velocities/vertical-speed-fps") * 60;
            st.si = clamp(st.si + 0.004 * ea * dt, -5, 25);
            pitch_to(dt, clamp(2 + 0.05 * ea - 0.01 * vs + st.si, -5, 30));
            wings(dt);
            if (st.a0 - g("/position/altitude-ft") > 100 or g("/velocities/vertical-speed-fps") * 60 < -800) {
                setprop(F ~ "stall-done", 1);
                setprop(F ~ "stall-alt-lost", st.a0 - g("/position/altitude-ft"));
            }
        }
    }
    if (mode != "stall") power(dt);
    setprop(F ~ "alive", g("/sim/time/elapsed-sec"));
};
var t = maketimer(0, step);
t.simulatedTime = 1;
t.start();
setprop(F ~ "loaded", 1);
print("Cosmic flight-test autopilot loaded");
