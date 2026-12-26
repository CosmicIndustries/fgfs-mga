# Test-only driver for the fish passage survey on the cloud bench (fishway-bench-test.sh). GPL-2.0-or-later.
# The bench has no Georgia scenery, so it moves the survey site to 700 m ahead of the aircraft (in the air
# over PHNL, at its own heading) and then:
#   1. a photo looking backwards gets no spot;
#   2. a photo of the dam above the survey's height limit (lowered for the test) is refused;
#   3. points the cockpit view at each of the five spots in turn and photographs it; each one counts once;
#   4. after the fifth: the survey has ended, a mission line (5 photos, no pay) and five photo lines are
#      written, the career state remembers it, and the bypass model is in the scene;
#   5. moves the site 60 km away: the bypass is taken away; moves it back: drawn again; with no survey
#      on record, fishway/test-draw=1 (the board check) draws it;
#   6. points the view down at the bypass for a picture (log line "fishway-driver: look").
# Every check is a "fishway-driver: PASS/FAIL ..." line in the log.

var main = func(addon) {
    var C = nil; var step = 0; var t0 = nil; var tw = 0;
    var say = func(s) { logprint(LOG_ALERT, "fishway-driver: ", s); };
    var fails = 0;
    var check = func(name, ok, detail = "") {
        say((ok ? "PASS " : "FAIL ") ~ name ~ (detail != "" ? " (" ~ detail ~ ")" : ""));
        if (!ok) fails += 1;
    };
    var modelWith = func(word) {
        foreach (var m; props.globals.getNode("/models", 1).getChildren("model"))
            if (find(word, m.getValue("path") or "") >= 0) return m;
        return nil;
    };
    var lines = func(path) {
        var out = [];
        var e = [];
        call(func { foreach (var l; split("\n", io.readfile(path))) if (size(l)) append(out, l); }, [], nil, nil, e);
        return out;
    };
    # point the cockpit view at lat/lon (on the ground) and return the photo
    var aim = func(lat, lon, fov = 40) {
        var eye = geo.viewer_position();
        var g = geo.elevation(lat, lon) or 0;
        var tgt = geo.Coord.new().set_latlon(lat, lon, g + 2);
        var brg = eye.course_to(tgt); var dist = eye.distance_to(tgt);
        var elev = math.atan2(g + 2 - eye.alt(), dist) * C.R2D;
        var off = brg - (getprop("/orientation/heading-deg") or 0);
        while (off > 180) off -= 360; while (off < -180) off += 360;
        setprop("/sim/current-view/heading-offset-deg", -off);
        setprop("/sim/current-view/goal-heading-offset-deg", -off);
        setprop("/sim/current-view/pitch-offset-deg", elev - (getprop("/orientation/pitch-deg") or 0));
        setprop("/sim/current-view/goal-pitch-offset-deg", elev - (getprop("/orientation/pitch-deg") or 0));
        setprop("/sim/current-view/field-of-view", fov);
        return dist;
    };
    var tick = func {
        if (!contains(globals, "mgaCareer")) return;
        C = globals["mgaCareer"];
        var t = getprop("/sim/time/elapsed-sec") or 0;
        if (t0 == nil) t0 = t;
        if (step == 0 and t - t0 > 6) {
            setprop("/sim/current-view/view-number", 0);
            setprop("/sim/mga-career/all-open", 1);      # missions in order is tested elsewhere
            C.stateN.setBoolValue("fishway-surveyed", 0);
            C.removeBypass();
            var p = C.moveLatLon(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), getprop("/orientation/heading-deg"), 700);
            setprop("/sim/mga-career/fishway/test-lat", p[0]);
            setprop("/sim/mga-career/fishway/test-lon", p[1]);
            C.fwStart();
            check("survey started with five spots", C.survey != nil and size(C.fw.stops) == 5);
            check("route loaded", size(C.fw.path) > 100 and C.fw.length > 600, sprintf("%d points, %.0f m", size(C.fw.path), C.fw.length));
            check("slope under the shad limit", C.fw.drop / C.fw.length < C.fw.limit, sprintf("1:%.0f", C.fw.length / C.fw.drop));
            check("no bypass before the survey", modelWith("fishway-bypass") == nil);
            step = 1;
        } elsif (step == 1) {
            setprop("/sim/current-view/heading-offset-deg", 180);
            setprop("/sim/current-view/pitch-offset-deg", 0);
            var r = C.photo();
            check("photo looking backwards gets no spot", r == nil and C.fwN.getValue("photographed") == 0);
            var keep = C.fw.agl; C.fw.agl = 10;
            var dam = C.fw.stops[4];
            aim(dam.lat, dam.lon);
            r = C.photo();
            C.fw.agl = keep;
            check("photo above the height limit refused", r == nil and C.fwN.getValue("photographed") == 0,
                  sprintf("%d ft AGL", getprop("/position/altitude-agl-ft") or 0));
            step = 2;
        } elsif (step >= 2 and step <= 6) {
            var i = step - 2;
            var s = C.fw.stops[i];
            var d = aim(s.lat, s.lon, 10);      # zoomed in: only this spot in the picture
            var r = C.photo();
            check("photo of " ~ s.name, r != nil and r.stop == s.name, sprintf("%.0f m, %s", d, r == nil ? "no photo" : r.stop));
            if (i == 0) {
                var again = C.photo();
                check("the same spot doesn't count twice", again == nil and C.fwN.getValue("photographed") == 1);
            }
            step += 1;
        } elsif (step == 7) {
            check("survey over after five", C.survey == nil and C.fwN.getValue("status") == "all five photographed",
                  C.fwN.getValue("status") or "");
            check("career state remembers the survey", C.stateN.getValue("fishway-surveyed"));
            var ex = C.exportDir();
            var m = lines(ex ~ "/missions.jsonl");
            var last = size(m) ? m[-1] : "";
            check("mission line: fish passage survey, 5 photos, no pay",
                  find("\"mission\":\"fish-passage-survey\"", last) >= 0 and find("\"paid_cents\":0", last) >= 0
                  and size(split("\"stop\":", last)) == 6, substr(last, 0, 120));
            tw = t;
            step = 8;
        } elsif (step == 8 and t - tw > 4) {
            var ph = lines(C.exportDir() ~ "/photos.jsonl");
            var n = 0;
            foreach (var l; ph) if (find("fish-passage-survey", l) >= 0) n += 1;
            check("photos kept for the logbook", n >= 5, n ~ " lines");
            check("bypass drawn", C.fwN.getValue("bypass-drawn") and modelWith("fishway-bypass") != nil);
            C.fw.lat += 0.6;
            tw = t; step = 9;
        } elsif (step == 9 and t - tw > 12) {
            check("bypass taken away 60 km off", modelWith("fishway-bypass") == nil and !C.fwN.getValue("bypass-drawn"));
            C.fw.lat -= 0.6;
            tw = t; step = 10;
        } elsif (step == 10 and t - tw > 12) {
            check("bypass drawn again near the dam", modelWith("fishway-bypass") != nil);
            # the board check's preview: with no survey on record, test-draw=1 draws it
            C.stateN.setBoolValue("fishway-surveyed", 0);
            C.removeBypass();
            setprop("/sim/mga-career/fishway/test-draw", 1);
            tw = t; step = 15;
        } elsif (step == 15 and t - tw > 12) {
            check("test-draw shows the bypass without a survey", modelWith("fishway-bypass") != nil and !C.stateN.getValue("fishway-surveyed"));
            setprop("/sim/mga-career/fishway/test-draw", 0);
            # for the picture: the bypass again, 900 m ahead of where the aircraft is now
            var p = C.moveLatLon(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), getprop("/orientation/heading-deg"), 1100);
            setprop("/sim/mga-career/fishway/test-lat", p[0]);
            setprop("/sim/mga-career/fishway/test-lon", p[1]);
            C.removeBypass(); C.fw = C.fwLoad(); C.drawBypass();
            tw = t; step = 20;
        } elsif (step == 20 and t - tw > 3) {
            var mid = C.fw.path[size(C.fw.path) / 2];
            setprop("/sim/rendering/draw-mask/aircraft", 0);   # the picture shows the ground, not the cabin
            foreach (var d; props.globals.getNode("/sim/gui/dialogs", 1).getChildren())
                fgcommand("dialog-close", props.Node.new({"dialog-name": d.getName()}));
            aim(mid[0], mid[1], 14);
            var po = getprop("/sim/current-view/pitch-offset-deg") + 2.5;   # the bypass below the middle of the picture
            setprop("/sim/current-view/pitch-offset-deg", po);
            setprop("/sim/current-view/goal-pitch-offset-deg", po);
            var ve = geo.viewer_position();
            say(sprintf("look at %.5f %.5f from %.5f %.5f %.0f m; view hdg-off %.1f pitch-off %.1f, aircraft hdg %.1f pitch %.1f",
                mid[0], mid[1], ve.lat(), ve.lon(), ve.alt(), getprop("/sim/current-view/heading-offset-deg"),
                getprop("/sim/current-view/pitch-offset-deg"), getprop("/orientation/heading-deg"), getprop("/orientation/pitch-deg")));
            say("look");
            tw = t; step = 21;
        } elsif (step == 21 and t - tw > 1) {
            fgcommand("screen-capture");
            say(sprintf("view now: hdg-off %.1f pitch-off %.1f; aircraft hdg %.1f pitch %.1f",
                getprop("/sim/current-view/heading-offset-deg"), getprop("/sim/current-view/pitch-offset-deg"),
                getprop("/orientation/heading-deg"), getprop("/orientation/pitch-deg")));
            tw = t; step = 11;
        } elsif (step == 11 and t - tw > 6) {
            say(fails ? "done with " ~ fails ~ " FAIL" : "done");
            step = 12;
        }
    };
    var timer = maketimer(0.5, func {
        var e = [];
        call(tick, [], nil, nil, e);
        if (size(e)) { say("FAIL driver error " ~ e[0] ~ " at " ~ (e[1] or "?") ~ ":" ~ (e[2] or "?")); step = 12; }
    });
    var go = func timer.start();
    if (getprop("/sim/signals/fdm-initialized")) go();
    else setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) go(); }, 0, 0);
};
