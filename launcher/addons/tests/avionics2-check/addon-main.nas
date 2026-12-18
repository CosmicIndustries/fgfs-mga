# Test-only (fgfs-mga, GPL-2.0-or-later), 2026-12-17: drives the G1000 NXi features (CosmicNXi.nas), mga-gtn and
# mga-lightbar on a paused sim and prints AV2CHECK lines; AV2CHECK DONE pass=N fail=M at the end, then quits
# unless /sim/av2/keep is true (for screenshots). Moves the aircraft by writing /position while paused.
var pass = 0; var fail = 0;
var out = func(t) { print("AV2CHECK " ~ t); };
var check = func(name, ok, detail="") {
    if (ok) pass += 1 else fail += 1;
    out((ok ? "PASS " : "FAIL ") ~ name ~ (detail == "" ? "" : "  (" ~ detail ~ ")"));
};
var at = func(lat, lon, hdg) {
    setprop("/position/latitude-deg", lat); setprop("/position/longitude-deg", lon);
    setprop("/orientation/heading-deg", hdg); setprop("/orientation/track-deg", hdg);
};
# Add-ons may not use settimer(); one-shot maketimer() timers instead (real time, so they run while paused).
var timers = [];
var later = func(d, f) { var t = maketimer(d, f); t.singleShot = 1; t.start(); append(timers, t); };
var steps = [];
var step = func(delay, f) { append(steps, [delay, f]); };
var run = func(i) {
    if (i >= size(steps)) {
        out(sprintf("DONE pass=%d fail=%d", pass, fail));
        if (!getprop("/sim/av2/keep")) later(1, func fgcommand("exit"));
        elsif (contains(globals, "fg1000") and getprop("/cosmic/nxi/status") == "ok")
            fg1000.FG1000.getOrCreateInstance().displayGUI(1, getprop("/sim/av2/pfd-scale") or 0.6);
        return;
    }
    call(steps[i][1], [], nil, nil, var err = []);
    if (size(err)) check("step " ~ i ~ " ran", 0, err[0]);
    later(steps[i][0], func run(i + 1));
};

var apt = nil; var rwy = nil; var pg = nil;
var along = func(m, side=0) {
    var c = geo.Coord.new().set_latlon(rwy.lat, rwy.lon).apply_course_distance(rwy.heading, m);
    if (side != 0) c.apply_course_distance(rwy.heading + 90, side);
    return c;
};

var nxiSteps = func {
    # COM station name: FlightGear's COM radio only looks up its station while the sim runs and has power.
    step(5, func {
        setprop("/sim/freeze/master", 0); setprop("/sim/freeze/clock", 0);
        setprop("/controls/gear/brake-parking", 1);
        setprop("/controls/electrical/switches/battery", 1); setprop("/controls/electrical/switches/avionics-master", 1);
        var f = nil;
        foreach (var cm; apt.comms()) if (string.match(cm.ident, "*TWR*") or string.match(cm.ident, "*TOWER*")) { f = cm.frequency; break; }
        if (f == nil and size(apt.comms())) f = apt.comms()[0].frequency;
        if (f != nil) setprop("/instrumentation/comm[0]/frequencies/selected-mhz", f);
        out("tuned COM1 " ~ (f == nil ? "nothing" : f) ~ "  comm volts " ~ (getprop("/systems/electrical/outputs/comm-nav[0]") or "nil"));
    });
    step(1, func {
        pg = fg1000.FG1000.getOrCreateInstance().getDisplay(1).PFDInstruments;
        fg1000.CosmicNXi.tick(pg);
        out("COM1 station: [" ~ (getprop("/cosmic/nxi/com1-station") or "") ~ "] name=" ~ (getprop("/instrumentation/comm[0]/station-name") or "")
            ~ " type=" ~ (getprop("/instrumentation/comm[0]/station-type") or "") ~ " apt=" ~ (getprop("/instrumentation/comm[0]/airport-id") or "")
            ~ " serviceable=" ~ (getprop("/instrumentation/comm[0]/serviceable") ? 1 : 0) ~ " q=" ~ (getprop("/instrumentation/comm[0]/signal-quality-norm") or 0));
        check("COM station name shown", (getprop("/cosmic/nxi/com1-station") or "") != "");
    });
    step(1, func {
        setprop("/sim/freeze/master", 1); setprop("/sim/freeze/clock", 1);
        check("NXi features loaded", getprop("/cosmic/nxi/status") == "ok", getprop("/cosmic/nxi/status") or "nil");
        pg = fg1000.FG1000.getOrCreateInstance().getDisplay(1).PFDInstruments;
        check("PFD top softkey is MAP/HSI", fg1000.PFDInstruments.topMenu == fg1000.CosmicNXi.topMenu);
        fg1000.CosmicNXi.setLayout(pg, "INSET");
        check("INSET MAP shows the inset", pg.getElement("PFD-Map").getVisible() and !pg._cosmicHsiGroup.getVisible());
        fg1000.CosmicNXi.setLayout(pg, "HSI");
        check("HSI MAP shows the map in the HSI, inset off",
            pg._cosmicHsiGroup.getVisible() and !pg.getElement("PFD-Map").getVisible(), getprop("/cosmic/nxi/hsi-layout"));
        check("HSI map range starts at 4nm", getprop("/cosmic/nxi/hsi-range") == "4nm", getprop("/cosmic/nxi/hsi-range"));
        pg.getController().handleRange(1);
        check("range knob zooms the HSI map out", getprop("/cosmic/nxi/hsi-range") == "6nm", getprop("/cosmic/nxi/hsi-range"));
        pg.getController().handleRange(-1); pg.getController().handleRange(-1);
        check("range knob zooms the HSI map in", getprop("/cosmic/nxi/hsi-range") == "3nm", getprop("/cosmic/nxi/hsi-range"));
        var n = 0; foreach (var l; pg._cosmicHsiMap.getMap().getChildren()) n += 1;
        check("HSI map has layers", n > 0, n ~ " children");
    });
    # Runway distance remaining: roll down the runway in steps.
    foreach (var case; [[3500, nil], [2900, 3000], [2500, 3000], [1900, 2000], [950, 1000], [450, 500]]) {
        (func(rem, want) {
            step(0.6, func {
                var c = along(rwy.length - rem * FT2M);
                at(c.lat(), c.lon(), rwy.heading);
                setprop("/velocities/groundspeed-kt", 60); setprop("/position/altitude-agl-ft", 3);
                fg1000.CosmicNXi.tick(pg);
                var got = getprop("/cosmic/nxi/rwy-remaining-ft");
                check(sprintf("runway remaining near %d ft", rem), abs(got - rem) < 60, got ~ " ft");
                if (want != nil) check(sprintf("callout %d at %d ft left", want, rem), getprop("/cosmic/nxi/rwy-callout") == want,
                    getprop("/cosmic/nxi/rwy-callout"));
            });
        })(case[0], case[1]);
    }
    step(0.6, func {
        check("runway message shown", pg._cosmicRwyGroup.getVisible());
        var c = along(1000, 120);   # off the side of the runway
        at(c.lat(), c.lon(), rwy.heading);
        fg1000.CosmicNXi.tick(pg);
        check("no runway value off the runway", getprop("/cosmic/nxi/rwy-remaining-ft") == -1);
        var c2 = along(1000);
        at(c2.lat(), c2.lon(), rwy.heading + 90);   # crossing it
        fg1000.CosmicNXi.tick(pg);
        check("no runway value when crossing it", getprop("/cosmic/nxi/rwy-remaining-ft") == -1);
    });
    step(0.5, func {
        var c = along(600); at(c.lat(), c.lon(), rwy.heading);
        setprop("/velocities/groundspeed-kt", 0);
    });
};

var gtnSteps = func {
    step(1, func {
        check("mga-gtn loaded", contains(globals, "mgaGtn"));
        mgaGtn.toggle();
        check("GTN window open", getprop("/sim/mga-gtn/visible"));
        foreach (var p; ["HOME", "FPL", "NRST", "MAP"]) { mgaGtn.show(p); check("GTN page " ~ p, getprop("/sim/mga-gtn/page") == p); }
        setprop("/instrumentation/comm[0]/frequencies/standby-mhz", 118.3);
        check("GTN typed standby accepted", mgaGtn.setStandby("COM", "120.25") and getprop("/instrumentation/comm[0]/frequencies/standby-mhz") == 120.25);
        check("GTN refuses a bad COM", !mgaGtn.setStandby("COM", "99.5"));
        var a = getprop("/instrumentation/comm[0]/frequencies/selected-mhz");
        mgaGtn.swap("COM");
        check("GTN swap", getprop("/instrumentation/comm[0]/frequencies/selected-mhz") == 120.25
            and getprop("/instrumentation/comm[0]/frequencies/standby-mhz") == a);
        check("GTN direct-to an airport", mgaGtn.directTo(getprop("/sim/av2/dto") or "PHJR"));
        check("GTN direct-to unknown refused", !mgaGtn.directTo("QQQQ9"));
    });
    step(2, func {
        out("GPS mode " ~ (getprop("/instrumentation/gps/mode") or "") ~ " wp1 " ~ (getprop("/instrumentation/gps/wp/wp[1]/ID") or ""));
        check("GPS flies direct to it", getprop("/instrumentation/gps/wp/wp[1]/ID") == (getprop("/sim/av2/dto") or "PHJR"),
            getprop("/instrumentation/gps/wp/wp[1]/ID") or "nil");
        mgaGtn.show("MAP");
        mgaGtn.setModel("650");
        check("GTN 650 size", getprop("/sim/mga-gtn/model") == "650" and getprop("/sim/mga-gtn/visible"),
            (getprop("/sim/mga-gtn/model") or "nil") ~ " visible " ~ (getprop("/sim/mga-gtn/visible") ? 1 : 0));
        mgaGtn.setModel("750");
        mgaGtn.show("MAP");
        mgaGtn.toggle();
        check("GTN hides on the second toggle", !getprop("/sim/mga-gtn/visible"));
        mgaGtn.toggle();
        check("GTN shows again", getprop("/sim/mga-gtn/visible"));
    });
};

var lightbarSteps = func {
    step(1, func {
        check("mga-lightbar loaded", contains(globals, "mgaLightbar"));
        var ag = contains({"at502b":1, "at802":1, "G-164":1, "Dromader":1, "an2":1}, getprop("/sim/aircraft") or "");
        check("lightbar opens by itself only in ag aircraft", (getprop("/sim/mga-lightbar/visible") ? 1 : 0) == ag,
            (getprop("/sim/aircraft") or "") ~ " visible " ~ (getprop("/sim/mga-lightbar/visible") ? 1 : 0));
        mgaLightbar.clear(); mgaLightbar.show(1);
        mgaLightbar.toggle();
        check("lightbar hides on toggle", !getprop("/sim/mga-lightbar/visible"));
        mgaLightbar.toggle();
        check("lightbar shows on toggle", getprop("/sim/mga-lightbar/visible"));
        var w = getprop("/sim/mga-lightbar/swath-width-ft");
        out("swath width " ~ w);
        var A = along(500); at(A.lat(), A.lon(), rwy.heading);
        mgaLightbar.mark();
        check("lightbar A marked", getprop("/sim/mga-lightbar/state") == "A");
        var B = along(2500); at(B.lat(), B.lon(), rwy.heading);
        mgaLightbar.mark();
        check("lightbar B marked", getprop("/sim/mga-lightbar/state") == "AB");
        setprop("/velocities/groundspeed-kt", 110);
        var P = along(2000, 3 * FT2M);    # 3 ft right of swath 1 (A-B)
        at(P.lat(), P.lon(), rwy.heading);
        mgaLightbar.update();
        var x = getprop("/sim/mga-lightbar/xtk-ft");
        check("3 ft right of the line: steer left 3 ft", abs(x + 3) < 0.5, x);
        check("lights on the left half", getprop("/sim/mga-lightbar/lit-led") < 12, getprop("/sim/mga-lightbar/lit-led"));
        # Turn around to the left (north side for runway 08) and come back on the other heading.
        var Q = along(2600, -(w - 4) * FT2M);
        at(Q.lat(), Q.lon(), rwy.heading + 180);
        mgaLightbar.update();
        check("turnaround to the left steps to swath 2 L", getprop("/sim/mga-lightbar/swath-number") == 2
            and getprop("/sim/mga-lightbar/swath-offset") == 1, getprop("/sim/mga-lightbar/swath-offset"));
        var x2 = getprop("/sim/mga-lightbar/xtk-ft");
        check("flying back, 4 ft short of swath 2: steer right 4 ft", abs(x2 - 4) < 0.6, x2);
        var R = along(500, -(2 * w - 1) * FT2M);
        at(R.lat(), R.lon(), rwy.heading);
        mgaLightbar.update();
        check("next turnaround steps to swath 3 L", getprop("/sim/mga-lightbar/swath-number") == 3, getprop("/sim/mga-lightbar/swath-offset"));
        setprop("/controls/ag/spray", 1); mgaLightbar.update();
        setprop("/velocities/groundspeed-kt", 0);
    });
};

var main = func(addon) {
    setlistener("/sim/signals/fdm-initialized", func(n) {
        if (!n.getBoolValue()) return;
        later(getprop("/sim/av2/delay") or 8, func {
            apt = airportinfo(getprop("/sim/presets/airport-id") or "PHNL");
            rwy = apt.runways[getprop("/sim/presets/runway") or "08L"];
            out("airport " ~ apt.id ~ " runway " ~ rwy.id ~ sprintf(" length %d m heading %.1f", rwy.length, rwy.heading));
            var what = getprop("/sim/av2/tests") or "nxi gtn lightbar";
            if (find("nxi", what) >= 0) nxiSteps();
            if (find("gtn", what) >= 0) gtnSteps();
            if (find("lightbar", what) >= 0) lightbarSteps();
            run(0);
        });
    }, 1, 0);
};
