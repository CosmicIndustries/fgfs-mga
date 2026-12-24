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
#      filing refused. The test date is set at the start so the whole run lands in 2026;
#   5. an ag job on Jul 15, 2027 (a 500 gal test hopper in the Warrior): this week's offers, a field
#      placed beside the airport, passes fed in one swath apart at 10 ft (half of them, then the fuel
#      6 gal of fuel counted, then the rest), reloads when the hopper runs dry, the job billed in full
#      with the fuel burned on its ledger line and the Form 4136 credit in the year's tax; a pass at
#      300 ft covers nothing;
#   6. a bug drop job: from Hawaii the nearest program is too far (refused, says where to fly); with the
#      block put beside the field, lines a program spacing apart at 2,000 ft AGL fill it, boxes are
#      reloaded, the block is billed in full and the flies released match the density; in air below
#      0 C nothing is released.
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
    var agPoint = func(f, u, v) {
        var h = f.hdg * C.D2R; var n = u * math.cos(h) - v * math.sin(h); var e = u * math.sin(h) + v * math.cos(h);
        return [f.lat + n / C.M_PER_DEG_LAT, f.lon + e / (C.M_PER_DEG_LAT * math.cos(f.lat * C.D2R))];
    };
    # passes one swath apart at 10 ft, from where the last call stopped, until coverage reaches upTo
    var agPasses = func(upTo) {
        var f = C.job.f; var w = C.swathM();
        var v = N.getValue("ag-v"); var dir = 1;
        while (C.job != nil and C.coverFrac(C.job.cov) < upTo and v < f.W / 2 + w) {
            C.job.last = nil;
            for (var u = -f.L / 2 - 30; u <= f.L / 2 + 30; u += 10) {
                var q = agPoint(f, dir * u, v);
                C.agSample(q[0], q[1], 10, 0.1);
                if (C.job == nil) break;
                if (C.job.hopper <= 0) { C.job.hopper = C.job.cap; C.job.last = nil; N.setValue("ag-reloads", N.getValue("ag-reloads") + 1); }
            }
            v += w; dir = -dir;
        }
        N.setValue("ag-v", v);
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
            step = 5;
            N.setValue("buy-t", t);
        } elsif (step == 5 and t - N.getValue("buy-t") > 1) {
            setprop("/sim/mga-career/test-date", "2027-07-15");
            setprop("/sim/mga-career/ag/test-hopper-gal", 500);
            var o = C.offers();
            check("ag: offers in July", size(o) > 0, size(o) ? sprintf("%d, first %s %d acres", size(o), o[0].job.id, o[0].acres) : "none");
            var p = geo.aircraft_position();
            var c = C.moveLatLon(p.lat(), p.lon(), getprop("/orientation/heading-deg") + 90, 1200);
            setprop("/sim/mga-career/ag/test-lat", c[0]); setprop("/sim/mga-career/ag/test-lon", c[1]); setprop("/sim/mga-career/ag/test-hdg", 40);
            var j = C.takeJob();
            check("ag: job taken, hopper loaded", j != nil and (j.hopper == 500 or j.hopper == 0), j == nil ? "none" : sprintf("%s %d ac, hopper %d", j.o.job.id, j.o.acres, j.hopper));
            if (j == nil) { step = 9; say("done"); return; }
            if (j.hopper == 0) j.hopper = 500;     # taken in the air: the test loads it
            N.setValue("ag-v", -j.f.W / 2 + C.swathM() / 2);
            N.setValue("ag-reloads", 0);
            agPasses(0.5);
            setprop("/sim/mga-career/ag/test-fuel-gal", 6);   # the 2-second hop burns almost nothing
            step = 6;
            N.setValue("buy-t", t);
        } elsif (step == 6 and t - N.getValue("buy-t") > 2) {
            agPasses(2);
            check("ag: field covered and billed in full", C.job == nil and getprop("/sim/mga-career/last/kind") == "job",
                  (getprop("/sim/mga-career/last/memo") or "") ~ sprintf(", %d reloads", N.getValue("ag-reloads")));
            var s = C.standing();
            check("ag: fuel burned on the job gives the farm fuel credit", s.ret.fuel_credit > 0,
                  sprintf("credit %.2f for %.1f gal", s.ret.fuel_credit, C.yearN(2027).getValue("farm-avgas-gal") or 0));
            var j2 = C.takeJob();
            var f = j2.f;
            for (var u = -f.L / 2; u <= f.L / 2; u += 10) { var q = agPoint(f, u, 0); C.agSample(q[0], q[1], 300, 0.1); }
            check("ag: a pass at 300 ft covers nothing", C.coverFrac(C.job.cov) == 0);
            C.callOffJob();
            setprop("/sim/mga-career/test-date", "2027-12-24");
            check("ag: no offers in December", size(C.offers()) == 0);
            setprop("/sim/mga-career/test-date", "");
            setprop("/sim/mga-career/ag/test-hopper-gal", 0);
            setprop("/sim/mga-career/ag/test-fuel-gal", 0);
            # bug drop jobs
            var far = C.takeRelease();
            check("release: too far from every program, refused", far == nil and C.rel == nil, getprop("/sim/mga-career/last-tip") or "");
            var p2 = geo.aircraft_position();
            var c2 = C.moveLatLon(p2.lat(), p2.lon(), 0, 6000);
            setprop("/sim/mga-career/release/test-lat", c2[0]); setprop("/sim/mga-career/release/test-lon", c2[1]);
            var r = C.takeRelease(0);
            check("release: Los Angeles medfly job taken by number", r != nil and r.o.prog.id == "medfly-la",
                  r == nil ? "none" : sprintf("%s %d sq mi, box %.1f M", r.o.prog.id, r.o.sqmi, r.box / 1e6));
            if (r != nil) {
                if (r.box == 0) r.box = r.o.prog["box-flies"];
                var f = r.f; var boxes = 0;
                # cold air first: nothing goes out
                C.relSample(f.lat, f.lon, 2000, -5); var q0 = agPoint(f, 300, 0); C.relSample(q0[0], q0[1], 2000, -5);
                check("release: none below 0 C", r.released == 0);
                var v = -f.W / 2 + r.line / 2; var dir = 1;
                while (C.rel != nil and v < f.W / 2 + r.line) {
                    C.rel.last = nil;
                    for (var u = -f.L / 2 - 100; u <= f.L / 2 + 100; u += 100) {
                        var q = agPoint(f, dir * u, v);
                        C.relSample(q[0], q[1], 2000, 15);
                        if (C.rel == nil) break;
                        if (C.rel.box <= 0) { C.rel.box = C.rel.o.prog["box-flies"]; C.rel.last = nil; boxes += 1; }
                    }
                    v += r.line; dir = -dir;
                }
                var want = r.o.sqmi * r.o.prog["per-sq-mi"];
                check("release: block billed in full", C.rel == nil and getprop("/sim/mga-career/last/kind") == "job",
                      (getprop("/sim/mga-career/last/memo") or "") ~ sprintf(", %d box reloads", boxes));
                check("release: flies released match the density", r.released > 0.9 * want and r.released < 1.25 * want,
                      sprintf("%.2f M of %.2f M", r.released / 1e6, want / 1e6));
            }
            setprop("/sim/mga-career/release/test-lat", 0);
            step = 9;
            say("done");
        }
    };
    maketimer(0.5, func {
        var err = [];
        call(tick, [], nil, nil, err);
        if (size(err)) { say("FAIL driver error: " ~ err[0] ~ " at " ~ (err[1] or "?") ~ ":" ~ (err[2] or "?")); step = 99; }
    }).start();
};
