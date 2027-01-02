# bench-rgatc: test-only add-on for the cloud FlightGear test bench (fgfs-mga, GPL-2.0-or-later).
# Flies with bench-pattern. At set pattern phases it tunes COM1 and makes a Red Griffin ATC call
# the way a pilot presses its buttons (RgATC.pilotRequest), and records every pilot and ATC line
# with the phase it came in, to $FG_HOME/Export/bench/<run>-rgatc.xml. It changes nothing in
# Red Griffin; it only wraps its log so the lines can be read.
# /sim/bench/rg-steps: "when:frequency:call;..." with call one of ready, approach, insight, ctr, taxi,
# radio; when is a bench-pattern phase, or tN for N seconds after the FDM is ready.
# /sim/bench/rg-hold: "lat,lon,alt_ft,heading,kt" pins the aircraft there (no terrain needed), and
# /sim/bench/rg-quit-after: seconds after the FDM is ready to quit (0 = leave it to bench-pattern).
var main = func(addon) {
    var later = func(sec, fn) { var t = maketimer(sec, fn); t.singleShot = 1; t.start(); return t; };
    var B = props.globals.getNode("/sim/bench", 1);
    var R = B.getNode("rgatc", 1);
    var lines = [];
    var name = B.getValue("run-name") or "rgatc";
    var record = func(who, text) {
        var n = R.addChild("line");
        n.setValue("who", who);
        n.setValue("phase", B.getValue("phase") or "");
        n.setDoubleValue("t", getprop("/sim/time/elapsed-sec") or 0);
        n.setValue("com1", sprintf("%.3f", getprop("/instrumentation/comm[0]/frequencies/selected-mhz") or 0));
        n.setValue("text", text);
        logprint(LOG_ALERT, "bench-rgatc: [", who, "] ", string.replace(text, "\n", " / "));
    };
    var write = func {
        io.write_properties(getprop("/sim/fg-home") ~ "/Export/bench/" ~ name ~ "-rgatc.xml", R);
    };
    var hooked = 0;
    var hook = func {
        if (hooked or !contains(globals, "RgATC") or !contains(RgATC, "addAtcLog")) return 0;
        hooked = 1;
        var origLog = RgATC.addAtcLog;
        RgATC.addAtcLog = func(text) { record("log", text); call(origLog, [text]); };
        var origPopup = RgATC.showPopup;
        RgATC.showPopup = func(text) { record("popup", text); call(origPopup, [text]); };
        # no sound on the bench: text only, so the reply timing does not wait on a voice
        RgATC.atcMessageMode = "Text only";
        # what the pilot's first press of Red Griffin's dialog key does: initialise and start its timer
        if (!RgATC.initialized) RgATC.initRgATC();
        if (!RgATC.rgatcTimer.isRunning) RgATC.rgatcTimer.start();
        R.setValue("hooked", 1);
        logprint(LOG_ALERT, "bench-rgatc: hooked Red Griffin");
        return 1;
    };
    var calls = { ready: "message_ready_for_departure", approach: "message_request_approach",
                  insight: "message_airfield_in_sight", ctr: "message_request_ctr",
                  taxi: "message_request_taxi", radio: "message_radio_check" };
    var steps = [];
    foreach (var s; split(";", B.getValue("rg-steps") or "")) {
        var p = split(":", s);
        if (size(p) == 3) append(steps, { phase: p[0], freq: num(p[1]), call: p[2], done: 0 });
    }
    var busyUntil = 0;
    var t0 = nil;
    var hold = split(",", B.getValue("rg-hold") or "");
    var pin = func {
        if (size(hold) != 5) return;
        setprop("/position/latitude-deg", num(hold[0]));
        setprop("/position/longitude-deg", num(hold[1]));
        setprop("/position/altitude-ft", num(hold[2]));
        setprop("/orientation/heading-deg", num(hold[3]));
        setprop("/orientation/pitch-deg", 0); setprop("/orientation/roll-deg", 0);
        setprop("/velocities/uBody-fps", num(hold[4]) * 1.68781);
        setprop("/velocities/vBody-fps", 0); setprop("/velocities/wBody-fps", 0);
    };
    var quitAfter = num(B.getValue("rg-quit-after") or 0) or 0;
    var radiosOn = func {
        # battery, alternator and avionics master on, as a pilot has them in the air (the bench
        # starts in the air with the switches off)
        foreach (var sw; ["battery", "alternator", "avionics-master"])
            setprop("/controls/electrical/switches/" ~ sw, 1);
        for (var i = 0; i < 2; i += 1) {
            var c = "/instrumentation/comm[" ~ i ~ "]/";
            setprop(c ~ "serviceable", 1);
            setprop(c ~ "power-btn", 1);
            if ((getprop(c ~ "volume") or 0) < 0.5) setprop(c ~ "volume", 0.8);
        }
    };
    var tick = func {
        hook();
        radiosOn();
        var ph = B.getValue("phase") or "";
        var t = getprop("/sim/time/elapsed-sec") or 0;
        if (t0 == nil) t0 = t;
        pin();
        if (quitAfter > 0 and t - t0 > quitAfter) { write(); fgcommand("exit"); return; }
        if (hooked and t >= busyUntil) {
            foreach (var st; steps) {
                if (st.done) continue;
                var due = left(st.phase, 1) == "t" and num(substr(st.phase, 1)) != nil
                          ? (t - t0 >= num(substr(st.phase, 1))) : (st.phase == ph);
                if (!due) break;   # steps run in order
                st.done = 1;
                setprop("/instrumentation/comm[0]/frequencies/selected-mhz", st.freq);
                var callName = st.call;
                later(3, func {
                    R.addChild("call").setValue(callName ~ " on " ~ sprintf("%.3f", getprop("/instrumentation/comm[0]/frequencies/selected-mhz")));
                    logprint(LOG_ALERT, "bench-rgatc: call ", callName, " in phase ", B.getValue("phase") or "",
                        " COM1 ", getprop("/instrumentation/comm[0]/frequencies/selected-mhz"),
                        " station '", getprop("/instrumentation/comm[0]/station-name") or "", "'",
                        " airport ", getprop("/instrumentation/comm[0]/airport-id") or "",
                        " quality ", getprop("/instrumentation/comm[0]/signal-quality-norm") or 0,
                        " operable ", getprop("/instrumentation/comm[0]/operable") or 0,
                        " status ", RgATC.aircraft_status, " approvedCtr ", RgATC.approvedCtr == nil ? "nil" : RgATC.approvedCtr.ident);
                    call(func RgATC.pilotRequest(RgATC[calls[callName]]), [], nil, nil, var err = []);
                    if (size(err)) record("error", err[0]);
                });
                busyUntil = t + 25;
                break;
            }
        }
        write();
    };
    var tm = maketimer(0.5, tick);
    setlistener("/sim/signals/fdm-initialized", func(v) { if (v.getBoolValue()) tm.start(); }, 1, 0);
    setlistener("/sim/signals/exit", func { R.setValue("status-at-exit", hooked ? RgATC.aircraft_status : -99); write(); });
}
