# Test-only driver: career missions open in order (career-order-bench-test.sh). GPL-2.0-or-later.
# The test writes a ledger with a paid lesson and a missions file with a finished fish survey into the order-check
# career before the flight, so the first run fills progress from them (lesson and fishway done, Bigfoot not).
var main = func(addon) {
    var C = nil; var step = 0; var t0 = nil; var fails = 0;
    var say = func(s) { logprint(LOG_ALERT, "order-driver: ", s); };
    var check = func(name, ok, detail = "") { say((ok ? "PASS " : "FAIL ") ~ name ~ (detail != "" ? " (" ~ detail ~ ")" : "")); if (!ok) fails += 1; };
    var tick = func {
        if (!contains(globals, "mgaCareer")) return;
        C = globals["mgaCareer"];
        var t = getprop("/sim/time/elapsed-sec") or 0;
        if (t0 == nil) t0 = t;
        if (step == 0 and t - t0 > 8) {
            check("career on in the order-check career", C.enabled() and C.profileName() == "order-check", C.profileName());
            check("filled from the old ledger and missions: lesson and survey done, Bigfoot not",
                  C.stepDone("lesson") and C.stepDone("fishway") and !C.stepDone("bigfoot"));
            C.fwStart();
            check("the survey waits for Bigfoot", C.survey == nil);
            C.takeRelease();
            check("the release waits too", C.rel == nil);
            setprop("/sim/mga-career/bigfoot/test-creepy-r", 1.0);
            setprop("/sim/mga-career/bigfoot/close", 1);
            C.start();
            check("Bigfoot is open (next in order)", C.hunt != nil);
            step = 1;
        } elsif (step == 1 and C.hunt != nil and C.hunt.elev != nil) {
            setprop("/sim/current-view/heading-offset-deg", 0); setprop("/sim/current-view/pitch-offset-deg", 0);
            setprop("/sim/current-view/field-of-view", 38);
            var g = C.photo();
            check("a clear Bigfoot photo", g != nil and g.grade == "clear", g == nil ? "no photo" : g.grade);
            check("the clear photo marks Bigfoot done", C.stepDone("bigfoot"));
            check("next in order is the release (the survey was already done)", C.nextStep().id == "release");
            C.fwStart();
            check("the survey opens again after Bigfoot", C.survey != nil);
            C.fwAbort();
            check("progress saved in career.xml", C.stateN.getValue("progress/bigfoot") and C.stateN.getValue("progress/filled"));
            say(fails ? "done with " ~ fails ~ " FAIL" : "done");
            step = 2;
        }
    };
    var timer = maketimer(0.5, func {
        var e = [];
        call(tick, [], nil, nil, e);
        if (size(e)) { say("FAIL driver error " ~ e[0] ~ " at " ~ (e[1] or "?") ~ ":" ~ (e[2] or "?")); step = 2; }
    });
    if (getprop("/sim/signals/fdm-initialized")) timer.start();
    else setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) timer.start(); }, 0, 0);
};
