# warrior-cockpit-probe: test-only add-on (fgfs-mga, GPL-2.0-or-later). Checks the warrior-cockpit items on
# the ground in the PA28 and quits. /sim/wc-probe/mode: ground (default), frost, shot, dart (needs an in-air start).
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
        then(1, func {
            setprop("/controls/engines/engine[0]/mixture", 0);
            setprop("/controls/engines/engine[0]/magnetos-switch", 0);
            setprop("/controls/gear/brake-parking", 1);
        });
        then(10, func {
            ok("engine-off", !g("/engines/engine[0]/running"), sprintf("engine off for the outside checks (%d rpm)", g("/engines/engine[0]/rpm")));
            # tie-downs only at a parking spot (the ramp); this start is on the runway
            mgaCockpit.tiedown("all", 1);
            ok("no-tiedown-on-runway", !g("/controls/mga/tiedown-left") and !g("/controls/mga/tiedown-tail"),
               "tie-downs refused on the runway (no rings there)");
            mgaCockpit.chocks(1);
            ok("chocks-anywhere", g("/controls/mga/chocks"), "chocks go in on the runway");
            mgaCockpit.chocks(0);
            var here = geo.aircraft_position();
            var spot = geo.Coord.new(here); spot.apply_course_distance(0, 9);
            var far = geo.Coord.new(here); far.apply_course_distance(0, 40);
            ok("spot-test", mgaCockpit.nearest_spot(here, [{name: "A", lat: spot.lat(), lon: spot.lon()}]) == "A"
               and mgaCockpit.nearest_spot(here, [{name: "B", lat: far.lat(), lon: far.lon()}]) == nil,
               "a spot 9 m away counts, one 40 m away doesn't");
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
    } elsif (mode == "dart") {
        # In the air over the runway (start with --in-air): engine running, push the nose into the ground the way
        # a lawn dart goes in, then check that the gear broke, the plane stayed down, the engine stopped, and that
        # PA28 > Repair Aircraft puts every leg back without breaking it again.
        var J = "/fdm/jsbsim/";
        var first = -1; var agl_at = 0; var rise = 0; var tick = nil; var t0 = 0;
        var any_wow = func { return g(J ~ "gear/unit[0]/WOW") or g(J ~ "gear/unit[1]/WOW") or g(J ~ "gear/unit[2]/WOW")
                                    or g(J ~ "contact/unit[4]/WOW") or g(J ~ "contact/unit[5]/WOW"); };
        then(4, func {
            ok("gear-limit", math.abs(g(J ~ "crash-stress/mga-gear-limit-fps") - 12.69) < 0.02,
               sprintf("break speed %.2f ft/s (1.5 x the 14 CFR 23.473 limit descent velocity)", g(J ~ "crash-stress/mga-gear-limit-fps")));
            ok("no-break-in-air", !g(J ~ "crash-stress/mga-nose-gear-broken") and !g(J ~ "crash-stress/mga-left-gear-broken")
               and !g(J ~ "crash-stress/mga-right-gear-broken"), "no leg broken before the hit");
            setprop("/controls/fuel/switches/selected-tank", 1);
            setprop("/controls/engines/engine[0]/mixture", 1);
            setprop("/controls/engines/engine[0]/magnetos-switch", 3);
            setprop("/fdm/jsbsim/propulsion/set-running", 0);
            setprop("/controls/engines/engine[0]/throttle", 0.75);
            setprop("/controls/flight/elevator-trim", 0.18);
        });
        then(4, func {
            ok("engine-before", g("/engines/engine[0]/running"), sprintf("engine running, %d rpm, %d kt, %d ft above the ground",
               g("/engines/engine[0]/rpm"), g("/velocities/airspeed-kt"), g("/position/altitude-agl-ft")));
            setprop("/controls/flight/elevator", g("/sim/wc-probe/push") or 0.3);     # stick forward, nose down
            t0 = g("/sim/time/elapsed-sec");
            tick = maketimer(0.1, func {
                var agl = g("/position/altitude-agl-ft");
                if (first < 0 and any_wow()) {
                    first = g("/sim/time/elapsed-sec"); agl_at = agl;
                    say(sprintf("hit: %.0f fpm down, pitch %.1f deg, %d kt", g("/velocities/vertical-speed-fps") * -60,
                        g("/orientation/pitch-deg"), g("/velocities/airspeed-kt")));
                    setprop("/controls/flight/elevator", 0);   # then hands off, stick neutral: the stock gear threw it back up here
                }
                if (first >= 0) rise = math.max(rise, agl - agl_at);
            });
            tick.start();
        });
        then(25, func {
            ok("hit", first >= 0, first >= 0 ? sprintf("hit the ground %.1f s after the push", first - t0) : "never reached the ground");
            var b = [g(J ~ "crash-stress/mga-nose-gear-broken"), g(J ~ "crash-stress/mga-left-gear-broken"), g(J ~ "crash-stress/mga-right-gear-broken")];
            ok("gear-broke", b[0] or b[1] or b[2], sprintf("broken: nose %d, left %d, right %d; nose leg hit at %d fpm", b[0], b[1], b[2],
               g(J ~ "crash-stress/mga-nose-gear-hit-fps") * 60));
            ok("nose-damage", g(J ~ "crash-stress/nose-damaged") and g(J ~ "gear/unit[0]/pos-norm") == 0,
               "stock nose damage set, nose leg taken away");
            ok("stayed-down", rise < 10, sprintf("rose %.1f ft after the hit (the stock gear bounced it back up)", rise));
            ok("engine-stopped", !g("/engines/engine[0]/running"), sprintf("engine %d rpm after the prop strike", g("/engines/engine[0]/rpm")));
            ok("slowed", g("/velocities/groundspeed-kt") < 20, sprintf("%.0f kt ground speed 25 s later", g("/velocities/groundspeed-kt")));
            tick.stop();
            setprop("/controls/flight/elevator", 0);
            libraries.crashStress.reset();             # PA28 > Repair Aircraft
            if (contains(globals, "acconfig")) call(func acconfig.failReset(), [], nil, nil, var e = []);
        });
        then(8, func {
            ok("repaired", !g(J ~ "crash-stress/mga-nose-gear-broken") and !g(J ~ "crash-stress/mga-left-gear-broken")
               and !g(J ~ "crash-stress/mga-right-gear-broken") and g(J ~ "gear/unit[0]/pos-norm") == 1
               and g(J ~ "gear/unit[1]/pos-norm") == 1 and g(J ~ "gear/unit[2]/pos-norm") == 1 and !g(J ~ "crash-stress/nose-damaged"),
               sprintf("after Repair Aircraft: legs %d %d %d, broken %d %d %d", g(J ~ "gear/unit[0]/pos-norm"), g(J ~ "gear/unit[1]/pos-norm"),
               g(J ~ "gear/unit[2]/pos-norm"), g(J ~ "crash-stress/mga-nose-gear-broken"), g(J ~ "crash-stress/mga-left-gear-broken"),
               g(J ~ "crash-stress/mga-right-gear-broken")));
            ok("on-its-wheels", g(J ~ "gear/unit[0]/WOW") and g(J ~ "gear/unit[1]/WOW") and g(J ~ "gear/unit[2]/WOW")
               and g(J ~ "crash-stress/mga-gear-armed"), sprintf("standing on its gear again (compression %.2f %.2f %.2f ft), breaking armed again",
               g(J ~ "gear/unit[0]/compression-ft"), g(J ~ "gear/unit[1]/compression-ft"), g(J ~ "gear/unit[2]/compression-ft")));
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
