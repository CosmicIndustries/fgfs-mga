# Test-only driver for mga-career on the bench (career-bench-test.sh). GPL-2.0-or-later.
# While the bench pattern pilot flies, this:
#   0. starts the board check's close sighting (in the grass off the left side of the runway) and
#      expects a clear photo looking ahead, zoomed in a little (fov 38), which ends that hunt;
#   1. starts a Bigfoot hunt with him standing 3 nm east of the field and takes a photo from the ramp
#      (expects no pay: too far, hidden or out of the picture);
#   2. on downwind, 900 ft AGL or more, puts him on the ground ahead so he's 50 deg below the eye,
#      and takes three photos: looking straight ahead (expects not-in-frame), looking 50 deg down with
#      the view zoomed to 30 deg (expects blurry), and zoomed to 12 deg (expects clear, which ends
#      the hunt and pays);
#   3. makes the bench's airport the home field, buys the hangar (the test copies a rates file where
#      it costs $1,000) and checks its model is in the scene;
#   4. the In-game Revenue Service: with the test date at May 1, 2026, a $60,000 job, an estimated tax
#      payment, then on Feb 1, 2027 the 2026 return (federal balance, penalty, Georgia) and a second
#      filing refused. The test date is set at the start so the whole run lands in 2026.
# Every check is a "career-driver: PASS/FAIL ..." line in the log; career-bench-test.sh reads them.

var main = func(addon) {
    var N = props.globals.getNode("/sim/career-driver", 1);
    var C = nil;
    var step = 0;
    var t0 = nil;
    var say = func(s) { logprint(LOG_ALERT, "career-driver: ", s); };
    var check = func(name, ok, detail = "") {
        say((ok ? "PASS " : "FAIL ") ~ name ~ (detail != "" ? " (" ~ detail ~ ")" : ""));
        N.setValue("fails", (N.getValue("fails") or 0) + (ok ? 0 : 1));
    };
    var modelWith = func(word) {
        foreach (var m; props.globals.getNode("/models", 1).getChildren("model"))
            if (find(word, m.getValue("path") or "") >= 0) return m;
        return nil;
    };
    var shot = func(label, pitchOff, fov, want) {
        setprop("/sim/current-view/pitch-offset-deg", pitchOff);
        setprop("/sim/current-view/goal-pitch-offset-deg", pitchOff);
        setprop("/sim/current-view/heading-offset-deg", 0);
        setprop("/sim/current-view/field-of-view", fov);
        var g = C.photo();
        check("photo " ~ label ~ " is " ~ want, g != nil and g.grade == want,
              g == nil ? "no photo" : sprintf("%s, %s", g.grade, g.why));
    };
    var tick = func {
        if (!contains(globals, "mgaCareer")) return;
        C = globals["mgaCareer"];
        var t = getprop("/sim/time/elapsed-sec") or 0;
        if (t0 == nil) t0 = t;
        if (step == 0 and t0 == t) setprop("/sim/mga-career/test-date", "2026-03-01");
        if (step == 0 and t - t0 > 8) {
            check("career is on", C.enabled());
            check("start balance from the test rates file", C.balance() == 50000, C.money(C.balance()));
            # the board check's close sighting: in the grass off the runway's left side
            # the friendly model every time here: no 3 AM or rare-night creepy one in this run
            setprop("/sim/mga-career/bigfoot/creepy-at-3am", 0);
            setprop("/sim/mga-career/bigfoot/test-creepy-r", 1.0);
            setprop("/sim/mga-career/bigfoot/close", 1);
            C.start();
            step = 10;
        } elsif (step == 10 and C.hunt != nil and C.hunt.elev != nil) {
            var d = C.distM(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), C.hunt.lat, C.hunt.lon);
            var rw = C.runwayUnder(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), getprop("/orientation/heading-deg"));
            var cr = rw == nil ? 0 : C.runwayUnder(C.hunt.lat, C.hunt.lon, rw.heading);
            check("close sighting off the runway, in front", rw != nil and cr == nil and d > 40 and d < 160,
                  sprintf("%.0f m, %s", d, getprop("/sim/mga-career/bigfoot/close-ground") or ""));
            check("close sighting model in the scene", modelWith("bigfoot.ac") != nil);
            setprop("/sim/current-view/heading-offset-deg", 0);
            setprop("/sim/current-view/pitch-offset-deg", 0);
            setprop("/sim/current-view/field-of-view", 38);   # zoomed in a little with x, still looking ahead
            var g = C.photo();
            setprop("/sim/current-view/field-of-view", 55);
            check("close sighting: photo zoomed in a little, looking ahead, is clear", g != nil and g.grade == "clear",
                  g == nil ? "no photo" : g.grade ~ ": " ~ g.why);
            check("close sighting ended with the clear photo", C.hunt == nil);
            setprop("/sim/mga-career/bigfoot/close", 0);
            var lat = getprop("/position/latitude-deg"); var lon = getprop("/position/longitude-deg");
            var p = C.moveLatLon(lat, lon, 90, 3 * 1852);
            setprop("/sim/mga-career/bigfoot/test-lat", p[0]);
            setprop("/sim/mga-career/bigfoot/test-lon", p[1]);
            setprop("/sim/mga-career/bigfoot/test-stand", 1);
            C.start();
            step = 1;
        } elsif (step == 1 and C.hunt != nil and C.hunt.elev != nil and C.hunt.model != nil) {
            check("Bigfoot model in the scene", modelWith("bigfoot.ac") != nil);
            var g = C.photo();
            check("photo from the ramp pays nothing", g != nil and g.cents == 0, g == nil ? "no photo" : g.grade ~ ": " ~ g.why);
            step = 2;
        } elsif (step == 2 and (getprop("/position/altitude-agl-ft") or 0) > 900 and math.abs(getprop("/orientation/roll-deg") or 0) < 3) {
            var agl = (getprop("/position/altitude-agl-ft") or 0) * FT2M;
            var hdg = getprop("/orientation/heading-deg");
            var p = C.moveLatLon(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), hdg, agl / math.tan(50 * C.D2R));
            C.hunt.lat = p[0]; C.hunt.lon = p[1]; C.hunt.hdg = hdg;
            C.updateModel();
            var pitch = getprop("/orientation/pitch-deg") or 0;
            # aim the eye 50 deg below the horizon, whatever the nose is doing
            var down = -50 - pitch;
            say(sprintf("downwind %d ft AGL, Bigfoot %d m ahead, pitch %.1f", agl * M2FT, agl / math.tan(50 * C.D2R), pitch));
            # let the spotter talk us on before the shots
            C.hunt.nextCall = 0;
            C.tick(0.01);
            check("spotter called his clock position", find("Spotter on the radio", getprop("/sim/mga-career/last-tip") or "") >= 0,
                  getprop("/sim/mga-career/last-tip") or "");
            shot("looking ahead", 0, 55, "not-in-frame");
            shot("looking down at 30 deg zoom", down, 30, "blurry");
            shot("looking down at 12 deg zoom", down, 12, "clear");
            setprop("/sim/current-view/pitch-offset-deg", 0);
            setprop("/sim/current-view/goal-pitch-offset-deg", 0);
            setprop("/sim/current-view/field-of-view", 55);
            check("clear photo ended the hunt", C.hunt == nil);
            check("Bigfoot model removed", modelWith("bigfoot.ac") == nil);
            check("mission paid", getprop("/sim/mga-career/last/kind") == "mission",
                  (getprop("/sim/mga-career/last/kind") or "") ~ " " ~ (getprop("/sim/mga-career/last/amount-cents") or 0));
            C.setHome();   # the bench's field (only Hawaii's scenery is on the bench)
            check("home field is the bench's airport", getprop("/sim/mga-career/state/home-field") == airportinfo().id,
                  getprop("/sim/mga-career/state/home-field") or "");
            C.buy("hangar");
            step = 3;
            N.setValue("buy-t", t);
        } elsif (step == 3 and t - N.getValue("buy-t") > 3) {
            check("hangar bought", C.owned("hangar"));
            check("hangar model in the scene", modelWith("hangar.ac") != nil);
            # the In-game Revenue Service
            setprop("/sim/mga-career/test-date", "2026-05-01");
            C.post("mission", 6000000, "bench: a $60,000 job for the tax check");
            var s = C.standing();
            check("tax: estimate due after a $60,000 job", s.owed > 1000 and C.dateText(s.due_day) == "Jun 15, 2026",
                  sprintf("%.2f by %s", s.owed, C.dateText(s.due_day)));
            check("tax: hangar depreciation counted", s.dep > 0, sprintf("%.2f", s.dep));
            var paid = s.owed;
            C.payEstimate();
            check("tax: estimate paid", getprop("/sim/mga-career/last/kind") == "tax-estimate" and
                  getprop("/sim/mga-career/last/amount-cents") == -int(paid * 100 + 0.5));
            setprop("/sim/mga-career/test-date", "2027-02-01");
            var before = C.balance();
            C.fileReturn();
            var g = C.stateN.getNode("tax/y2026");
            var T = C.taxRules(2026);
            var pp = C.periodProfit(2026); var prof = 0; foreach (var v; pp) prof += v;
            var r = C.taxReturn(T, prof, C.depreciationFor(2026, T));
            check("tax: 2026 return filed", g.getValue("filed") == 1 and math.abs(g.getValue("federal-tax") - r.federal) < 0.01,
                  sprintf("federal %.2f, Georgia %.2f", g.getValue("federal-tax") or -1, g.getValue("georgia-tax") or -1));
            check("tax: return cost federal balance + penalty + Georgia", before - C.balance() > r.georgia * 100,
                  C.money(before - C.balance()));
            var serial = getprop("/sim/mga-career/last/serial");
            C.fileReturn();
            check("tax: second filing refused", getprop("/sim/mga-career/last/serial") == serial);
            setprop("/sim/mga-career/test-date", "");
            step = 4;
            say("done");
        }
    };
    maketimer(0.5, func {
        var err = [];
        call(tick, [], nil, nil, err);
        if (size(err)) { say("FAIL driver error: " ~ err[0] ~ " at " ~ (err[1] or "?") ~ ":" ~ (err[2] or "?")); step = 99; }
    }).start();
};
