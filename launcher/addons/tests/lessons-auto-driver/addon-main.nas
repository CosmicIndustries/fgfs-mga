# Test-only add-on: plays a scripted straight-in autorotation with FlightGear's null flight model
# (--fdm=null), so the mga-lessons autorotation engine can be checked end to end in a real
# FlightGear without a helicopter flight model. Never installed by install.sh. GPL-2.0-or-later.
#
# It writes position, attitude, velocities, airspeed, the wheels' weight-on-wheels and two test
# properties that a test copy of the lesson reads: /sim/lessons-test/rotor-rpm (real RPM, 510 =
# 100 %) and /sim/lessons-test/power (false = power off).
#
# /sim/lessons-test/mode:
#   auto-good  power off 839 m before runway 04L, glide 65 kt with the rotor at 103 % (a short dip
#              to 95 % at the entry), flare from 40 ft, touch down about at the landing point
#   auto-bad   the same entry, glide 82 kt with the rotor at 93 %: lands about 840 ft long
#   xc-good    a short cross-country (test copy: Honolulu PHNL, a fix 4 nm west, Kalaeloa PHJR,
#              1,500 ft, 105 kt) flown on the course line, on time, then a landing at Kalaeloa
#   xc-bad     the same at 45 kt, 350 ft high, and 4 nm right of the middle of the second leg
#   ils-good   an ILS to PHNL 04R (test copy of the KMCN lesson: IIUM 110.5, intercept 1,800 ft,
#              DA 213): tunes NAV1, joins the localizer 10 nm out at 1,800 ft, 90 kt, rides the
#              needles' own geometry (localizer and glideslope antennas from FlightGear's nav data)
#              to the runway and lands
#   ils-bad    the same tuning, but meets the glideslope 250 ft high, drifts 0.4 nm right and
#              250 ft above the glideslope mid-final, flies 75 and 100 kt by turns, and goes missed
#              at the DA
# When the lesson has finished it saves /sim to $FG_HOME/Export/lessons-test-driver.xml and quits.

var main = func(addon) {
    var log = props.globals.getNode("/sim/lessons-test", 1);
    var mode = log.getValue("mode") or "auto-good";
    if (substr(mode, 0, 3) == "xc-") return xcMain(log, mode);
    if (substr(mode, 0, 4) == "ils-") return ilsMain(log, mode);
    var bad = mode == "auto-bad";
    var M2FT = 3.2808399; var KT2FPS = 1.6878099;
    var set = setprop;
    var rw = nil; var t0 = nil; var x = 0; var agl = 700; var phase = "wait"; var doneT = nil;
    var glideKt = bad ? 82 : 65; var gs = glideKt;
    var go = func(p) { phase = p; log.setValue("phase", p); logprint(LOG_ALERT, "lessons-test: phase ", p, " at t=", getprop("/sim/time/elapsed-sec")); };
    var k = props.globals.getNode("/input/keyboard/key[4]");
    var kb = k != nil ? k.getNode("binding") : nil;
    logprint(LOG_ALERT, "lessons-test: key4 name=", k != nil ? k.getValue("name") : "none",
             " command=", kb != nil ? kb.getValue("command") : "none",
             " script=", kb != nil ? (kb.getValue("script") or "") : "");
    log.setValue("power", 1);
    log.setValue("rotor-rpm", 530);
    var place = func(hdg, ktGs, fpm, pitch, wow) {
        var c = geo.Coord.new(rw.thr);
        c.apply_course_distance(rw.hdg, x);
        var elev = geo.elevation(c.lat(), c.lon());
        if (elev == nil) elev = rw.fieldM;
        set("/position/latitude-deg", c.lat());
        set("/position/longitude-deg", c.lon());
        set("/position/altitude-ft", (elev * M2FT) + agl);
        set("/position/altitude-agl-ft", agl);
        set("/orientation/heading-deg", hdg);
        set("/orientation/pitch-deg", pitch);
        set("/orientation/roll-deg", 0);
        var v = ktGs * KT2FPS;
        set("/velocities/speed-north-fps", v * math.cos(hdg * math.pi / 180));
        set("/velocities/speed-east-fps", v * math.sin(hdg * math.pi / 180));
        set("/velocities/vertical-speed-fps", -fpm / 60);
        set("/velocities/airspeed-kt", ktGs);
        set("/instrumentation/airspeed-indicator/indicated-speed-kt", ktGs);
        for (var i = 0; i < 3; i += 1) set("/gear/gear[" ~ i ~ "]/wow", wow);
    };
    var last = nil;
    var tick = func {
        var t = getprop("/sim/time/elapsed-sec") or 0;
        var dt = last == nil ? 0 : t - last; last = t;
        if (phase == "wait") {
            var apt = airportinfo("PHNL");
            var r = apt.runways["04L"];
            rw = {thr: geo.Coord.new().set_latlon(r.lat, r.lon), hdg: r.heading, fieldM: apt.elevation};
            x = -1500; agl = 700; t0 = t;
            set("/instrumentation/airspeed-indicator/serviceable", 0);
            go("cruise");
        }
        if (phase == "cruise") {
            x += 70 * KT2FPS / M2FT * dt;
            place(rw.hdg, 70, 0, 0, 0);
            if (x >= -839) { log.setValue("power", 0); go("glide"); }
            return;
        }
        if (phase == "glide") {
            x += glideKt * KT2FPS / M2FT * dt;
            agl -= 1500 / 60 * dt;
            if (log.getValue("glide-t0") == nil) log.setValue("glide-t0", t);
            var since = t - log.getValue("glide-t0");
            log.setValue("rotor-rpm", 510 * (since < 1.5 ? 0.95 : (bad ? 0.93 : 1.03)));
            place(rw.hdg, glideKt, 1500, -2, 0);
            if (agl <= 40) { gs = glideKt; go("flare"); }
            return;
        }
        if (phase == "flare") {
            # 6 s: ground speed falls to 5 kt, 40 ft lost, nose up then level from 8 ft
            gs = math.max(5, gs - (glideKt - 5) / 6 * dt);
            x += gs * KT2FPS / M2FT * dt;
            agl -= 40 / 6 * dt;
            log.setValue("rotor-rpm", 510 * 1.08);
            if (agl <= 0) { agl = 0; place(rw.hdg, gs, 0, 0, 1); go("ground"); doneT = t; return; }
            place(rw.hdg, gs, 400, agl > 8 ? 10 : 0, 0);
            return;
        }
        if (phase == "ground") {
            gs = math.max(0, gs - 5 * dt);
            x += gs * KT2FPS / M2FT * dt;
            log.setValue("rotor-rpm", 510);
            place(rw.hdg, gs, 0, 0, 1);
            if ((getprop("/sim/mga-lessons/last-result/lesson") or "") != "" or t - doneT > 20) {
                logprint(LOG_ALERT, sprintf("lessons-test: touchdown x=%.0f m (landing point 152 m)", log.getValue("td-x") or 0));
                io.write_properties(getprop("/sim/fg-home") ~ "/Export/lessons-test-driver.xml", props.globals.getNode("/sim"));
                go("done");
                fgcommand("exit");
            }
            if (log.getValue("td-x") == nil) log.setValue("td-x", x);
        }
    };
    var timer = maketimer(0.05, func {
        var err = [];
        call(tick, [], nil, nil, err);
        if (size(err)) { logprint(LOG_ALERT, "lessons-test: driver error: ", err[0], " line ", err[2] or "?"); timer.stop(); fgcommand("exit"); }
    });
    setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) timer.start(); }, 1, 0);
};

var xcMain = func(log, mode) {
    var bad = mode == "xc-bad";
    var M2FT = 3.2808399; var KT2FPS = 1.6878099; var NM = 1852;
    var set = setprop;
    var gs = bad ? 45 : 105; var cruise = bad ? 1850 : 1500;
    var wps = nil; var leg = 0; var along = 0; var alt = nil; var phase = "wait"; var last = nil; var doneT = nil;
    var k = props.globals.getNode("/input/keyboard/key[4]");
    var kb = k != nil ? k.getNode("binding") : nil;
    logprint(LOG_ALERT, "lessons-test: key4 name=", k != nil ? k.getValue("name") : "none",
             " command=", kb != nil ? kb.getValue("command") : "none", " script=", kb != nil ? (kb.getValue("script") or "") : "");
    var go = func(p) { phase = p; log.setValue("phase", p); logprint(LOG_ALERT, "lessons-test: phase ", p, " at t=", getprop("/sim/time/elapsed-sec")); };
    var tick = func {
        var t = getprop("/sim/time/elapsed-sec") or 0;
        var dt = last == nil ? 0 : t - last; last = t;
        if (phase == "wait") {
            wps = [];
            foreach (var id; ["PHNL", "FIX", "PHJR"]) {
                if (id == "FIX") { append(wps, {c: geo.Coord.new().set_latlon(21.3334, -157.9957), elev: 0}); continue; }
                var a = airportinfo(id);
                append(wps, {c: geo.Coord.new().set_latlon(a.lat, a.lon), elev: a.elevation * M2FT});
            }
            alt = wps[0].elev + 500;
            set("/instrumentation/airspeed-indicator/serviceable", 0);
            go("fly");
            return;
        }
        if (phase == "done") return;
        var a = wps[leg].c; var b = wps[leg + 1].c;
        var crs = a.course_to(b); var len = a.distance_to(b);
        var spd = phase == "landed" ? 0 : gs;
        along += spd * KT2FPS / M2FT * dt;
        if (along >= len and leg + 2 < size(wps)) { along -= len; leg += 1; a = wps[leg].c; b = wps[leg + 1].c; crs = a.course_to(b); len = a.distance_to(b); }
        var c = geo.Coord.new(a);
        c.apply_course_distance(crs, math.min(along, len));
        # off course on the middle of the second leg, back on the line for the last 1.5 nm
        if (bad and leg == 1 and along > 0.5 * NM and along < len - 1.5 * NM) c.apply_course_distance(crs + 90, 4 * NM);
        var toDest = c.distance_to(wps[size(wps) - 1].c) / NM;
        var vs = 0;
        if (phase == "fly") {
            if (leg == size(wps) - 2 and toDest < 3) vs = -700;      # the lesson copy's descent-nm
            elsif (alt < cruise) vs = 700;
            alt += vs / 60 * dt;
            if (vs > 0 and alt > cruise) alt = cruise;
            var field = wps[size(wps) - 1].elev;
            if (leg == size(wps) - 2 and (along >= len or alt <= field)) {
                alt = field; go("landed"); doneT = t;
            }
        }
        var wow = phase == "landed" ? 1 : 0;
        var tt = log.getValue("trace-t");
        if (tt == nil or t - tt >= 60) {
            log.setValue("trace-t", t);
            logprint(LOG_ALERT, sprintf("lessons-test: trace t=%.0f leg=%d along=%.1f nm alt=%.0f to-dest=%.1f nm", t, leg, along / NM, alt, toDest));
        }
        set("/position/latitude-deg", c.lat());
        set("/position/longitude-deg", c.lon());
        set("/position/altitude-ft", alt);
        set("/position/altitude-agl-ft", wow ? 0 : 500);
        set("/orientation/heading-deg", crs);
        set("/orientation/pitch-deg", 0);
        set("/orientation/roll-deg", 0);
        var v = spd * KT2FPS;
        set("/velocities/speed-north-fps", v * math.cos(crs * math.pi / 180));
        set("/velocities/speed-east-fps", v * math.sin(crs * math.pi / 180));
        set("/velocities/vertical-speed-fps", vs / 60);
        set("/velocities/airspeed-kt", spd);
        set("/instrumentation/airspeed-indicator/indicated-speed-kt", spd);
        for (var i = 0; i < 3; i += 1) set("/gear/gear[" ~ i ~ "]/wow", wow);
        if (phase == "landed" and ((getprop("/sim/mga-lessons/last-result/lesson") or "") != "" or t - doneT > 120)) {
            io.write_properties(getprop("/sim/fg-home") ~ "/Export/lessons-test-driver.xml", props.globals.getNode("/sim"));
            go("done");
            fgcommand("exit");
        }
    };
    var timer = maketimer(0.05, func {
        var err = [];
        call(tick, [], nil, nil, err);
        if (size(err)) { logprint(LOG_ALERT, "lessons-test: driver error: ", err[0], " line ", err[2] or "?"); timer.stop(); fgcommand("exit"); }
    });
    setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) timer.start(); }, 1, 0);
};

var ilsMain = func(log, mode) {
    var bad = mode == "ils-bad";
    var M2FT = 3.2808399; var KT2FPS = 1.6878099; var NM = 1852; var D2R = math.pi / 180;
    var set = setprop;
    # PHNL 04R ILS from FlightGear's nav data: localizer IIUM and its glideslope antenna
    var loc = geo.Coord.new().set_latlon(21.33050600, -157.90362500);
    var gsAnt = geo.Coord.new().set_latlon(21.31499700, -157.92413900);
    var crs = 52.860; var gsElevFt = 6; var faf = bad ? 2050 : 1800; var da = 213;
    var d = 10 * NM;           # distance out from the glideslope antenna, along the course
    var alt = faf; var phase = "wait"; var last = nil; var doneT = nil; var gs = 90; var vs = 0; var low = nil;
    var k = props.globals.getNode("/input/keyboard/key[4]");
    var kb = k != nil ? k.getNode("binding") : nil;
    logprint(LOG_ALERT, "lessons-test: key4 name=", k != nil ? k.getValue("name") : "none",
             " command=", kb != nil ? kb.getValue("command") : "none", " script=", kb != nil ? (kb.getValue("script") or "") : "");
    var go = func(p) { phase = p; log.setValue("phase", p); logprint(LOG_ALERT, "lessons-test: phase ", p, " at t=", getprop("/sim/time/elapsed-sec")); };
    var tick = func {
        var t = getprop("/sim/time/elapsed-sec") or 0;
        var dt = last == nil ? 0 : t - last; last = t;
        if (phase == "wait") {
            # the radio needs avionics power, as in the real aeroplane (c172p switches)
            set("/controls/switches/master-bat", 1);
            set("/controls/switches/master-alt", 1);
            set("/controls/switches/master-avionics", 1);
            set("/instrumentation/nav[0]/frequencies/selected-mhz", 110.5);
            set("/instrumentation/nav[0]/radials/selected-deg", 43);
            set("/instrumentation/airspeed-indicator/serviceable", 0);
            go("level");
            return;
        }
        if (phase == "done") return;
        var spd = gs;
        if (phase != "landed" and phase != "missed" and bad and d < 6 * NM) spd = (math.mod(int(t / 20), 2) == 0) ? 75 : 100;
        if (phase == "landed") { gs = math.max(0, gs - 5 * dt); spd = gs; }
        d -= spd * KT2FPS / M2FT * dt;
        # the point on the course line d metres before the glideslope antenna (abeam it)
        var c = geo.Coord.new(gsAnt);
        var rel = (gsAnt.course_to(loc) - crs) * D2R;
        var y = gsAnt.distance_to(loc) * math.sin(rel);       # the antenna sits y m off the centerline
        c.apply_course_distance(crs + 90, y);
        c.apply_course_distance(crs + 180, d);
        var path = gsElevFt + d * M2FT * math.tan(3 * D2R);
        if (phase == "level") {
            vs = 0;
            if (path <= alt) go("glideslope");
        } elsif (phase == "glideslope") {
            var target = path + ((bad and d < 5 * NM and d > 2.5 * NM) ? 250 : 0);
            vs = (target - alt) / math.max(dt, 0.01) * 60;
            alt = target;
            if (bad and alt <= da) { low = alt; go("missed"); }
            elsif (!bad and alt <= gsElevFt + 13 + 2) { alt = 13; go("landed"); doneT = t; }
        } elsif (phase == "missed") {
            vs = 700; alt += vs / 60 * dt;
        }
        if (bad and d < 5 * NM and d > 2.5 * NM and phase != "missed") c.apply_course_distance(crs + 90, 0.4 * NM);
        var wow = phase == "landed" ? 1 : 0;
        var tt = log.getValue("trace-t");
        if (tt == nil or t - tt >= 20) {
            log.setValue("trace-t", t);
            logprint(LOG_ALERT, sprintf("lessons-test: trace t=%.0f %s d=%.2f nm alt=%.0f loc=%.2f gs=%.2f in-range=%s nav-volts=%.1f lesson=%s", t, phase, d / NM, alt,
                     getprop("/instrumentation/nav[0]/heading-needle-deflection-norm") or 0,
                     getprop("/instrumentation/nav[0]/gs-needle-deflection-norm") or 0,
                     getprop("/instrumentation/nav[0]/in-range") ? "y" : "n", getprop("/systems/electrical/outputs/nav[0]") or 0,
                     getprop("/sim/mga-lessons/phase") or ""));
        }
        set("/position/latitude-deg", c.lat());
        set("/position/longitude-deg", c.lon());
        set("/position/altitude-ft", alt);
        set("/position/altitude-agl-ft", wow ? 0 : alt - 13);
        set("/orientation/heading-deg", crs);
        set("/orientation/pitch-deg", 0);
        set("/orientation/roll-deg", 0);
        var v = spd * KT2FPS;
        set("/velocities/speed-north-fps", v * math.cos(crs * D2R));
        set("/velocities/speed-east-fps", v * math.sin(crs * D2R));
        set("/velocities/vertical-speed-fps", (phase == "glideslope" ? -spd * KT2FPS * math.tan(3 * D2R) : vs / 60));
        set("/velocities/airspeed-kt", spd);
        set("/instrumentation/airspeed-indicator/indicated-speed-kt", spd);
        for (var i = 0; i < 3; i += 1) set("/gear/gear[" ~ i ~ "]/wow", wow);
        var over = (getprop("/sim/mga-lessons/last-result/lesson") or "") != "";
        if ((phase == "landed" and (over or t - doneT > 120)) or (phase == "missed" and (over or alt > da + 1000))) {
            io.write_properties(getprop("/sim/fg-home") ~ "/Export/lessons-test-driver.xml", props.globals.getNode("/sim"));
            go("done");
            fgcommand("exit");
        }
    };
    var timer = maketimer(0.05, func {
        var err = [];
        call(tick, [], nil, nil, err);
        if (size(err)) { logprint(LOG_ALERT, "lessons-test: driver error: ", err[0], " line ", err[2] or "?"); timer.stop(); fgcommand("exit"); }
    });
    setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) timer.start(); }, 1, 0);
};
