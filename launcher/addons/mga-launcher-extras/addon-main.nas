# MGA launcher extras: applies the launcher's fuel, payload, random-failure, seat-position and
# altimeter choices once the flight model is ready. Everything is read from /sim/mga-extras/;
# a value below 0 (or missing) means "leave the aircraft's own value".

var ROOT = "/sim/mga-extras/";
var getnum = func(name) {
    var v = getprop(ROOT ~ name);
    if (v == nil or v == "") return -1;
    var n = num(v);
    return n == nil ? -1 : n;
};

var report = [];
# print(), not logprint(LOG_INFO, ...): FlightGear's default log level hides LOG_INFO, so these never reached the
# board's terminal
var note = func(text) { append(report, text); print("mga-launcher-extras: ", text); };

var apply_fuel = func {
    var requested = getnum("fuel-fraction");
    if (requested < 0) return;
    var f = math.max(0.0, math.min(1.0, requested));
    if (f != requested) note(sprintf("fuel fraction %.2f is outside 0..1; clamped to %.2f", requested, f));
    var n = 0;
    foreach (var t; props.globals.getNode("/consumables/fuel", 1).getChildren("tank")) {
        var cap = t.getValue("capacity-gal_us");
        if (cap == nil or cap <= 0) continue;
        if (t.getValue("selected") == 0 and t.getValue("hidden")) continue;
        t.setValue("level-gal_us", cap * f);
        n += 1;
    }
    note(sprintf("fuel %d%% in %d tank(s)", f * 100, n));
};

var PAYLOAD = [
    ["pilot-lb",    "pilot|left front|front left|captain|seat 1|driver"],
    ["front-lb",    "copilot|co-pilot|right front|front right|front pass|passenger 1|instructor|seat 2"],
    ["rear-lb",     "rear|back|aft pass|passenger [23]|seat [34]"],
    ["baggage-lb",  "baggage|cargo|luggage"],
];
var apply_payload = func {
    var weights = props.globals.getNode("/payload", 1).getChildren("weight");
    foreach (var p; PAYLOAD) {
        var lb = getnum(p[0]);
        if (lb < 0) continue;
        var hits = [];
        foreach (var w; weights) {
            var name = string.lc(w.getValue("name") or "");
            if (regex_any(name, p[1])) append(hits, w);
        }
        if (!size(hits)) { note(p[0] ~ ": this aircraft has no matching seat or station"); continue; }
        var requested_each = lb / size(hits);
        var actual = 0;
        foreach (var w; hits) {
            var each = requested_each;
            var mx = w.getValue("max-lb");
            if (mx != nil and mx > 0 and each > mx) each = mx;
            w.setValue("weight-lb", each);
            actual += each;
        }
        note(sprintf("%s %.0f/%.0f lb assigned across %d station(s)%s",
                     p[0], actual, lb, size(hits), actual + 0.5 < lb ? " (station limits applied)" : ""));
    }
};
var regex_any = func(text, alternatives) {
    foreach (var a; split("|", alternatives)) {
        # tiny matcher: plain substring, with [..] character classes for one character
        if (glob_find(text, a)) return 1;
    }
    return 0;
};
var glob_find = func(text, pat) {
    var cls = find("[", pat);
    if (cls < 0) return find(pat, text) >= 0;
    var close = find("]", pat);
    var pre = substr(pat, 0, cls);
    var set = substr(pat, cls + 1, close - cls - 1);
    var post = substr(pat, close + 1);
    for (var i = 0; i < size(set); i += 1) {
        if (find(pre ~ chr(set[i]) ~ post, text) >= 0) return 1;
    }
    return 0;
};

var apply_failures = func {
    var mtbf = getnum("random-mtbf");
    if (mtbf > 0) {
        setprop("/sim/failure-manager/global-mtbf", mtbf);
        if (contains(globals, "compat_failure_modes"))
            compat_failure_modes.apply_global_mtbf(mtbf);
        note(sprintf("random failures, one every %d min on average", mtbf / 60));
    }
};

var seat_base = nil;   # capture the aircraft's original view once; FDM reset can fire again
var apply_seat = func {
    if (getprop(ROOT ~ "eye-set") != 1) return;
    var up = num(getprop(ROOT ~ "eye-up-m") or 0) or 0;
    var fwd = num(getprop(ROOT ~ "eye-fwd-m") or 0) or 0;
    var cfg = props.globals.getNode("/sim/view[0]/config", 1);
    if (seat_base == nil)
        seat_base = [cfg.getValue("y-offset-m") or 0, cfg.getValue("z-offset-m") or 0];
    var y = seat_base[0] + up;
    var z = seat_base[1] - fwd;   # FlightGear's z points aft
    cfg.setValue("y-offset-m", y);
    cfg.setValue("z-offset-m", z);
    if ((getprop("/sim/current-view/view-number") or 0) == 0) {
        setprop("/sim/current-view/y-offset-m", y);
        setprop("/sim/current-view/z-offset-m", z);
    }
    note(sprintf("pilot eye %+.2f m up, %+.2f m forward", up, fwd));
};

var apply_altimeter = func {
    var inhg = getnum("altimeter-inhg");
    if (inhg < 25 or inhg > 33) return;
    foreach (var a; props.globals.getNode("/instrumentation", 1).getChildren("altimeter"))
        a.setValue("setting-inhg", inhg);
    note(sprintf("altimeter %.2f inHg", inhg));
};


# engine running at start: battery, alternator, avionics, fuel pump, mixture rich, mags BOTH, crank
var start_timer = nil;
var apply_start = func {
    if (start_timer != nil) { start_timer.stop(); start_timer = nil; }
    if (getprop(ROOT ~ "start-running") != 1) return;
    if (getprop("/engines/engine[0]/running")) { note("engine already running"); return; }
    foreach (var p; ["/controls/electrical/switches/battery", "/controls/electrical/battery",
                     "/controls/electrical/switches/alternator", "/controls/electrical/alternator",
                     "/controls/electrical/switches/avionics-master", "/controls/electrical/avionics-master",
                     "/controls/engines/engine[0]/fuel-pump", "/controls/fuel/switches/pump"])
        if (getprop(p) != nil) setprop(p, 1);
    setprop("/controls/engines/engine[0]/mixture", 1);
    setprop("/controls/engines/engine[0]/throttle", 0.12);
    # aircraft with a key switch (PA28: 0 off .. 3 both, 4 start) crank through the key, others through the starter
    var key = getprop("/controls/engines/engine[0]/magnetos-switch") != nil;
    setprop("/controls/engines/engine[0]/magnetos", 3);
    if (key) setprop("/controls/engines/engine[0]/magnetos-switch", 4);
    else setprop("/controls/engines/engine[0]/starter", 1);
    var tries = 0;
    start_timer = maketimer(0.5, func {
        tries += 1;
        if (getprop("/engines/engine[0]/running") or tries > 16) {
            if (key) setprop("/controls/engines/engine[0]/magnetos-switch", 3);
            else setprop("/controls/engines/engine[0]/starter", 0);
            if (getprop("/controls/fuel/switches/pump") != nil) setprop("/controls/fuel/switches/pump", 0);
            setprop("/controls/engines/engine[0]/throttle", 0.08);
            start_timer.stop();
            setprop(ROOT ~ "start-result", getprop("/engines/engine[0]/running") ? "running" : "did not start");
        }
    });
    start_timer.start();
    note("engine start sequence");
};

# reset the flight after a crash or structural damage
var crash_pending = 0;
var reset_by_us = 0;
var crash_timer = nil;
var crash_check = func(n) {
    if (!n.getBoolValue() or crash_pending or getprop(ROOT ~ "crash-reset") != 1) return;
    crash_pending = 1;
    print("mga-launcher-extras: crash (", n.getPath(), "), resetting the flight in 3 seconds (launcher setting Reset after a crash)");
    screen.log.write("Crash: resetting the flight in 3 seconds");
    crash_timer = maketimer(3, func { crash_pending = 0; reset_by_us = 1; fgcommand("reset"); });
    crash_timer.singleShot = 1;
    crash_timer.start();
};
var crash_watching = 0;
var watch_crashes = func {
    if (getprop(ROOT ~ "crash-reset") != 1 or crash_watching) return;
    crash_watching = 1;
    setlistener("/sim/crashed", crash_check, 0, 0);
    foreach (var part; ["nose", "lwing", "rwing", "htail", "vtail"])
        setlistener("/fdm/jsbsim/crash-stress/" ~ part ~ "-damaged", crash_check, 0, 0);
    note("crash reset on");
};

# auto mixture: full rich up to 3,000 ft density altitude, then leaned about 4 % per 1,000 ft
var mix_timer = nil;
var watch_mixture = func {
    if (getprop(ROOT ~ "auto-mixture") != 1 or mix_timer != nil) return;
    mix_timer = maketimer(1, func {
        if (!getprop("/engines/engine[0]/running")) return;
        var da = getprop("/environment/density-altitude-ft");
        if (da == nil) da = getprop("/position/altitude-ft") or 0;
        var m = 1.0 - math.max(0, da - 3000) / 1000 * 0.04;
        setprop("/controls/engines/engine[0]/mixture", math.max(0.6, math.min(1.0, m)));
    });
    mix_timer.start();
    note("auto mixture on");
};

var timer = nil;   # kept here so the timer is not garbage-collected

# One line when FlightGear starts a full reset (File > Reset, Shift-Esc, a change of aircraft, this add-on's crash
# reset, or another add-on's fgcommand("reset")) or moves the flight (Location dialog, fgcommand("reposition")):
# the board log of 2026-12-31 showed two resets with no clue why. /sim/signals/reinit turns true at the start of
# both, while Nasal still runs. A full reset is the one followed by a new "Creating osgViewer::CompositeViewer".
var damaged = func {
    var out = [];
    foreach (var part; ["nose", "lwing", "rwing", "htail", "vtail"])
        if (getprop("/fdm/jsbsim/crash-stress/" ~ part ~ "-damaged")) append(out, part);
    return size(out) ? string.join(" ", out) : "none";
};
var log_reset = func(n) {
    if (!n.getBoolValue()) return;
    var wow = getprop("/gear/gear[0]/wow") or getprop("/gear/gear[1]/wow") or getprop("/gear/gear[2]/wow");
    print(sprintf("mga-launcher-extras: FlightGear reset or move of the flight; %s; /sim/crashed %s; damaged parts %s; %s at %d kt, %d ft",
        reset_by_us ? "this add-on's crash reset asked for it" : "not this add-on's crash reset (File > Reset, Shift-Esc, aircraft change, Location dialog or another add-on)",
        getprop("/sim/crashed") ? "yes" : "no", damaged(), wow ? "on the ground" : "in the air",
        getprop("/velocities/groundspeed-kt") or 0, getprop("/position/altitude-ft") or 0));
};

var main = func(addon) {
    setlistener("/sim/signals/reinit", log_reset, 0, 0);
    setlistener("/sim/signals/fdm-initialized", func(n) {
        if (!n.getBoolValue()) return;   # runs again after a reset, so the choices come back
        report = [];
        # give the aircraft's own start-up scripts two seconds first, so these choices win
        timer = maketimer(2, func {
            foreach (var f; [apply_fuel, apply_payload, apply_failures, apply_seat, apply_altimeter, apply_start, watch_crashes, watch_mixture]) {
                var err = [];
                call(f, [], nil, nil, err);
                if (size(err)) logprint(LOG_ALERT, "mga-launcher-extras: ", err[0], " at line ", err[2] or "?");
            }
            if (size(report)) {
                var text = report[0];
                for (var i = 1; i < size(report); i += 1) text = text ~ "; " ~ report[i];
                setprop(ROOT ~ "applied", text);
            }
        });
        timer.singleShot = 1;
        timer.start();
    }, 1, 0);
};
