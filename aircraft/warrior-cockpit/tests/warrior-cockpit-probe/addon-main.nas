# warrior-cockpit-probe: test-only add-on (fgfs-mga, GPL-2.0-or-later). Checks the warrior-cockpit items on
# the ground in the PA28 and quits. /sim/wc-probe/mode: ground (default), frost, shot.
# Log lines: "warrior-cockpit-probe: PASS|FAIL name: detail", last "warrior-cockpit-probe: DONE pass=N fail=M".
var main = func(addon) {
    var P = props.globals.getNode("/sim/wc-probe", 1);
    var pass = 0; var fail = 0;
    var say = func(t) { logprint(LOG_ALERT, "warrior-cockpit-probe: ", t); };
    var ok = func(name, cond, detail) {
        if (cond) pass += 1; else fail += 1;
        say((cond ? "PASS " : "FAIL ") ~ name ~ ": " ~ detail);
    };
    var g = func(p) { var v = getprop(p); return v == nil ? 0 : v; };
    var ramp_models = func {
        var n = 0;
        foreach (var m; props.globals.getNode("/models", 1).getChildren("model"))
            if (find("mga-ramp", m.getValue("path") or "") >= 0) n += 1;
        return n;
    };
    var steps = []; var wait = 0; var i = 0;
    var then = func(secs, fn) { append(steps, [secs, fn]); };
    var engine_start = func {
        setprop("/controls/gear/brake-parking", 0);
        setprop("/controls/electrical/switches/battery", 1);
        setprop("/controls/electrical/switches/alternator", 1);
        setprop("/controls/fuel/switches/selected-tank", 1);
        setprop("/controls/engines/engine[0]/mixture", 1);
        setprop("/controls/engines/engine[0]/throttle", 0.1);
        setprop("/controls/engines/engine[0]/magnetos-switch", 4);
        setprop("/controls/engines/engine[0]/starter", 1);
        settimer(func {
            setprop("/controls/engines/engine[0]/magnetos-switch", 3);
            setprop("/controls/engines/engine[0]/starter", 0);
            if (!g("/engines/engine[0]/running")) setprop("/fdm/jsbsim/propulsion/set-running", 0);
        }, 3);
    };
    var mode = P.getValue("mode") or "ground";
    var shot = func(name) {
        setprop("/sim/paths/screenshot-dir", getprop("/sim/fg-home") ~ "/Export/bench");
        fgcommand("screen-capture");
        say("SHOT " ~ name);
    };

    if (mode == "ground") {
        then(6, func {
            ok("loaded", contains(globals, "mgaCockpit"), "mgaCockpit namespace");
            setprop("/sim/mga-cockpit/force-ramp", 1);
            mgaCockpit.set_start_state();
        });
        then(6, func {
            ok("ramp-state", g("/controls/mga/chocks") and g("/controls/mga/wheel-hold") and g("/controls/mga/yoke-belted")
               and !g("/controls/mga/seat-belts"), "chocks, hold, yoke belted, belts loose");
            ok("ramp-models", ramp_models() == 5, ramp_models() ~ " ramp models in /models (want 5)");
            setprop("/controls/flight/elevator", 0.8); setprop("/controls/flight/aileron", 0.8);
        });
        then(3, func {
            var e = g("/fdm/jsbsim/fcs/elevator-yoke"); var a = g("/fdm/jsbsim/fcs/aileron-yoke");
            ok("yoke-belt-holds", math.abs(e + 0.6) < 0.05 and math.abs(a) < 0.05,
               sprintf("stick 0.8/0.8 -> yoke elevator %.2f aileron %.2f (want -0.60, 0.00)", e, a));
            mgaCockpit.yoke_belt(0);
        });
        then(3, func {
            var e = g("/fdm/jsbsim/fcs/elevator-yoke");
            ok("yoke-free", math.abs(e - 0.8) < 0.05, sprintf("released: yoke elevator %.2f (want 0.80)", e));
            setprop("/controls/flight/elevator", 0); setprop("/controls/flight/aileron", 0);
            mgaCockpit.stall_vane();
            ok("vane-no-power", !g("/sim/mga-cockpit/stall-warning-checked"), "vane lifted, master off: not checked");
            setprop("/controls/electrical/switches/battery", 1);
        });
        then(3, func {
            ok("bus", g("/systems/electrical/bus/main") >= 8, sprintf("main bus %.1f V", g("/systems/electrical/bus/main")));
            mgaCockpit.stall_vane();
            ok("vane-horn", g("/controls/mga/stall-vane-test") and g("/sim/mga-cockpit/stall-warning-checked"),
               "vane lifted with the master on: horn condition true, line checked");
            setprop("/controls/switches/annun-test", 1);
        });
        then(1, func {
            setprop("/controls/switches/annun-test", 0);
            ok("annun-latch", g("/sim/mga-cockpit/annun-tested"), "annunciator test remembered");
            engine_start();
        });
        then(8, func {
            ok("engine", g("/engines/engine[0]/running"), sprintf("running, %.0f rpm", g("/engines/engine[0]/rpm")));
            setprop("/controls/engines/engine[0]/throttle", 0.75);
            P.setValue("x0", geo.aircraft_position().lat());
        });
        then(15, func {
            var gs = g("/velocities/groundspeed-kt");
            ok("chocks-hold", gs < 0.5, sprintf("%.0f rpm, ground speed %.2f kt (want under 0.5)", g("/engines/engine[0]/rpm"), gs));
            ok("hold-warning", g("/sim/mga-cockpit/hold-warned"), "the pilot is told the chocks or ropes are still on");
            mgaCockpit.chocks(0);
            ok("no-chocks-pull-running", g("/controls/mga/chocks"), "pulling the chocks with the engine running is refused");
            setprop("/controls/engines/engine[0]/throttle", 0);
            setprop("/controls/engines/engine[0]/mixture", 0);
        });
        then(25, func {
            ok("engine-stopped", !g("/engines/engine[0]/running"), sprintf("%.0f rpm", g("/engines/engine[0]/rpm")));
            setprop("/controls/engines/engine[0]/magnetos-switch", 0);
            mgaCockpit.chocks(0);
            mgaCockpit.tiedown("all", 0);
        });
        then(2, func {
            ok("unchocked", !g("/controls/mga/wheel-hold") and ramp_models() == 0,
               "hold " ~ g("/controls/mga/wheel-hold") ~ ", " ~ ramp_models() ~ " ramp models left");
            engine_start();
        });
        then(8, func { setprop("/controls/engines/engine[0]/throttle", 0.45); });
        then(12, func {
            var gs = g("/velocities/groundspeed-kt");
            ok("rolls-free", gs > 2, sprintf("ground speed %.1f kt at %.0f rpm", gs, g("/engines/engine[0]/rpm")));
            setprop("/controls/gear/brake-left", 1); setprop("/controls/gear/brake-right", 1);
        });
        then(2, func {
            ok("brakes-latch", g("/sim/mga-cockpit/brakes-checked"), "brake check remembered");
            setprop("/controls/engines/engine[0]/throttle", 0);
            setprop("/fdm/jsbsim/extra/door-main-cmd", 1);
        });
        then(2, func {
            ok("door-open-unlatches", !g("/controls/mga/door-latched"), "opening the door undoes the latch");
            setprop("/fdm/jsbsim/extra/door-main-cmd", 0);
        });
        then(3, func {
            mgaCockpit.door_latch();
            ok("door-latch", g("/controls/mga/door-latched"), "closed, then latched");
            var cb = 1;
            ok("breakers", g("/sim/mga-cockpit/breakers-in"), "all breakers in");
            setprop("/controls/electrical/circuit-breakers/trim", 1);
        });
        then(1, func {
            ok("breaker-out", !g("/sim/mga-cockpit/breakers-in"), "a popped breaker shows");
            setprop("/controls/electrical/circuit-breakers/trim", 0);
        });
    } elsif (mode == "frost") {
        var f0 = 0;
        then(32, func {
            say("weather: " ~ (getprop("/environment/metar/data") or "none"));
            f0 = g("/sim/mga-cockpit/glass/front-frost");
            ok("frost-at-dawn", f0 > 0.3, sprintf("%.1f C air, %.1f C dew point, glass %.1f C: frost %.2f, sky cooling on",
               g("/environment/temperature-degc"), g("/environment/dewpoint-degc"), g("/sim/mga-cockpit/glass/front-degc"), f0));
            engine_start();
        });
        then(8, func {
            setprop("/controls/engines/engine[0]/throttle", 0.25);
            setprop("/controls/switches/cabin-heat-cmd", 1);
            setprop("/controls/switches/defroster-cmd", 1);
            setprop("/sim/speed-up", 8);
        });
        then(25, func {
            var ff = g("/sim/mga-cockpit/glass/front-frost"); var sf = g("/sim/mga-cockpit/glass/side-frost");
            ok("defroster-first", ff < sf, sprintf("about 3 min of heat and defrost: windshield %.2f, side windows %.2f (cabin %.1f C, windshield %.1f C)",
               ff, sf, g("/sim/mga-cockpit/glass/cabin-degc"), g("/sim/mga-cockpit/glass/front-degc")));
        });
        then(50, func {
            setprop("/sim/speed-up", 1);
            var ff = g("/sim/mga-cockpit/glass/front-frost"); var sf = g("/sim/mga-cockpit/glass/side-frost");
            ok("defroster-clears", ff < f0 * 0.3, sprintf("about 10 min: windshield %.2f, side %.2f (cabin %.1f C, windshield %.1f C)",
               ff, sf, g("/sim/mga-cockpit/glass/cabin-degc"), g("/sim/mga-cockpit/glass/front-degc")));
        });
    } elsif (mode == "shot") {
        # Drawing on the bench runs well under 1 fps, so each picture gets a long wait, and the
        # capture shows the frame drawn before it: two captures per view, the second is the one to look at.
        var close = func {
            foreach (var d; ["welcome_dlg", "init_dlg", "main_dlg", "rendering_dlg"])
                if (contains(globals, "acconfig") and contains(acconfig, d)) call(func acconfig[d].close(), [], nil, nil, var e = []);
        };
        then(8, func {
            close();
            setprop("/sim/mga-cockpit/force-ramp", 1);
            mgaCockpit.set_start_state();
            setprop("/sim/current-view/view-number", 1);
        });
        then(60, func { close(); shot("outside-1"); });
        then(30, func { shot("outside-2"); });
    }

    var t = maketimer(0.5, func {
        if (i >= size(steps)) {
            say(sprintf("DONE pass=%d fail=%d", pass, fail));
            t.stop();
            settimer(func fgcommand("exit"), 1);
            return;
        }
        wait += 0.5;
        if (wait < steps[i][0]) return;
        wait = 0;
        call(steps[i][1], [], nil, nil, var err = []);
        if (size(err)) { fail += 1; say("FAIL step " ~ i ~ ": " ~ err[0]); }
        i += 1;
    });
    setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getValue()) t.start(); }, 1, 0);
};
