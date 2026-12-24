# mga-airstart: a flight started in the air begins with the engine running (fgfs-mga, GPL-2.0-or-later).
#
# Why: FlightGear's --in-air start sets /sim/presets/running and JSBSim starts the engines, but many
# aircraft reset their own systems to cold and dark when the flight model starts. FGAddon's PA28
# (the MGA Warrior) sets magnetos and mixture to 0 in systems.ENG.init(), so a 1500 ft start glides
# down with the engine stopped (cloud bench, 2024.1.7: rpm 0, about 700 fpm down, on the ground in
# about 2 minutes). This add-on does nothing on the ground.
#
# In the air, a second after the flight model starts (after the aircraft's own start-up scripts):
#  1. If the aircraft has its own ready-for-takeoff panel state (acconfig.takeoff, as FGAddon's
#     PA28 and other IDG-style aircraft do), run it, so its own switches, avionics and starter are used.
#  2. Otherwise set mixture rich, both magnetos, fuel and the battery, alternator and avionics
#     switches that the aircraft has (only properties that already exist), and ask JSBSim to
#     start the engines (/fdm/jsbsim/propulsion/set-running).
#  3. Set cruise throttle: FlightGear's own trim throttle when its trim passed, else
#     /sim/mga-airstart/throttle (default 0.75).
#  4. Ten seconds later, if an engine still isn't running, do step 2 once more, and log the result.
# Results go to /sim/mga-airstart (state, how, throttle, engines-running) and the log.

var N = "/sim/mga-airstart";
var started = 0;
var timers = [];
# add-ons may not call settimer() in FlightGear 2024.1; a one-shot maketimer does the same.
var later = func(sec, f) { var t = maketimer(sec, f); t.singleShot = 1; t.start(); append(timers, t); };

var have = func(p) { return props.globals.getNode(p) != nil; };
var setIfThere = func(p, v) { if (have(p)) setprop(p, v); };

# Engines the flight model really has: FGAddon's PA28 has three /engines/engine nodes for one engine.
var engineCount = func {
    var j = props.globals.getNode("/fdm/jsbsim/propulsion");
    if (j != nil) {
        var n = size(j.getChildren("engine"));
        if (n > 0) return n;
    }
    return size(props.globals.getNode("/engines", 1).getChildren("engine"));
};

var runningCount = func {
    var n = 0;
    var all = props.globals.getNode("/engines", 1).getChildren("engine");
    for (var i = 0; i < size(all) and i < engineCount(); i += 1)
        if (all[i].getValue("running")) n += 1;
    return n;
};

var genericStart = func {
    var engines = props.globals.getNode("/controls/engines", 1).getChildren("engine");
    foreach (var c; engines) {
        var p = c.getPath();
        setprop(p ~ "/mixture", 1);
        setprop(p ~ "/magnetos", 3);
        setIfThere(p ~ "/magnetos-switch", 3);
        setIfThere(p ~ "/cutoff", 0);
        setIfThere(p ~ "/fuel-pump", 1);
    }
    foreach (var p; ["/controls/electrical/switches/battery", "/controls/electrical/switches/alternator",
                     "/controls/electrical/switches/avionics-master", "/controls/electrical/battery",
                     "/controls/electrical/alternator", "/controls/switches/master-bat",
                     "/controls/switches/master-alt", "/controls/switches/master-avionics",
                     "/controls/fuel/switches/pump"])
        setIfThere(p, 1);
    if (have("/fdm/jsbsim")) setprop("/fdm/jsbsim/propulsion/set-running", -1);
};

var cruiseThrottle = func {
    if (getprop("/fdm/trim/trimmed")) {
        var t = getprop("/fdm/trim/throttle");
        if (t != nil and t > 0.05) return [t, "FlightGear's trim"];
    }
    return [getprop(N ~ "/throttle") or 0.75, "cruise setting"];
};

var setThrottle = func {
    var t = cruiseThrottle();
    foreach (var c; props.globals.getNode("/controls/engines", 1).getChildren("engine"))
        setprop(c.getPath() ~ "/throttle", t[0]);
    setprop(N ~ "/throttle", t[0]);
    return t;
};

# Level-flight elevator trim at the cruise throttle, per aircraft, measured on the cloud bench
# (FlightGear 2024.1.7, in-air start at 1500 ft, 100 kt, throttle 0.75; FlightGear's elevator trim is
# positive nose down). FGAddon PA28-161-160 (the MGA Warrior): 0.15 climbed about 130 fpm at 94 kt,
# 0.25 sank about 350 fpm at 110 kt, so 0.18 is about level near 100 kt. JSBSim's own trim
# (/fdm/jsbsim/simulation/do_simple_trim) is not used: when it fails it throws and FlightGear stops
# (bench), and FlightGear's start-up trim already fails for this start. Aircraft not in the table keep
# their own trim. /sim/mga-airstart/elevator-trim overrides the table.
var LEVEL_TRIM = { "PA28-161-160": 0.18 };
var setTrim = func {
    var t = getprop(N ~ "/elevator-trim");
    var from = "set by hand";
    if (t == nil) {
        var id = getprop("/sim/aircraft") or "";
        if (!contains(LEVEL_TRIM, id)) { setprop(N ~ "/trim", "the aircraft's own"); return; }
        t = LEVEL_TRIM[id];
        from = "measured level trim for " ~ id;
    }
    setprop("/controls/flight/elevator-trim", t);
    setprop(N ~ "/trim", sprintf("%.2f (%s)", t, from));
};

var start = func {
    if (started) return;
    started = 1;
    if (getprop("/sim/presets/onground") or getprop(N ~ "/enabled") == 0) {
        setprop(N ~ "/state", "on the ground, nothing done");
        return;
    }
    var how = "";
    var acc = contains(globals, "acconfig") ? globals["acconfig"] : nil;
    if (acc != nil and typeof(acc) == "hash" and contains(acc, "takeoff") and typeof(acc["takeoff"]) == "func") {
        how = "the aircraft's own ready-for-takeoff panel state";
        call(acc["takeoff"], [], nil, nil, var err = []);
        if (size(err)) { how = "own panel state failed (" ~ err[0] ~ "), set by mga-airstart"; genericStart(); }
    } else {
        how = "mixture, magnetos and switches set by mga-airstart";
        genericStart();
    }
    setprop(N ~ "/how", how);
    # The aircraft's own panel state cranks, then sets idle throttle once the engine runs. Set cruise
    # throttle and trim as soon as it runs (a late change starts a bigger pitch swing), or after 6 s.
    var waited = 0;
    var cruise = func {
        var t = setThrottle();
        setTrim();
        logprint(LOG_INFO, sprintf("mga-airstart: in-air start, engine started by %s; throttle %.2f (%s), elevator trim %s",
            how, t[0], t[1], getprop(N ~ "/trim")));
        # The panel state's own "engine running, set idle" step may still come after ours: set it again.
        later(4, func {
            var now = getprop("/controls/engines/engine[0]/throttle") or 0;
            if (math.abs(now - t[0]) > 0.01) {
                setThrottle();
                logprint(LOG_INFO, sprintf("mga-airstart: the aircraft set throttle %.2f after us; cruise %.2f again", now, t[0]));
            }
        });
    };
    var poll = maketimer(0.25, func {
        waited += 0.25;
        if ((runningCount() > 0 and waited >= 1) or waited >= 6) {
            poll.stop();
            later(0.5, cruise);
        }
    });
    poll.start();
    append(timers, poll);
    later(8, func {
        if (contains(globals, "acconfig") and contains(globals["acconfig"], "ps_loaded_dlg"))
            call(func { acconfig.ps_loaded_dlg.close(); }, [], nil, nil, var e2 = []);
    });
    later(12, func {
        if (runningCount() < engineCount()) {
            genericStart();
            setThrottle();
            setprop(N ~ "/how", how ~ ", then set running by mga-airstart");
        }
        var r = runningCount();
        setprop(N ~ "/engines-running", r);
        setprop(N ~ "/state", r > 0 ? "engine running" : "engine not running");
        logprint(LOG_INFO, sprintf("mga-airstart: %d of %d engines running, %d rpm, %.0f kt", r, engineCount(),
            getprop("/engines/engine[0]/rpm") or 0, getprop("/velocities/airspeed-kt") or 0));
    });
};

var main = func(addon) {
    setlistener("/sim/signals/fdm-initialized", func(v) {
        if (v.getBoolValue()) later(1, start);
    }, 1, 0);
};
