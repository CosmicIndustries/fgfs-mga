# mga-lessons engine: reads lesson files, follows the flight through the lesson's phases, collects
# the samples each criterion needs, grades them with score.nas and writes the result.
# Reads the property tree only; it never moves a control. GPL-2.0-or-later.
#
# Result files (schema mga-lesson-result/1, see README.md):
#   $FG_HOME/Export/mga-lessons/<yyyymmdd-hhmmss>-<lesson id>.json   one lesson, full detail
#   $FG_HOME/Export/mga-lessons/history.jsonl                        one line per lesson flown
# Career mode and the Python report tool read these; nothing else is needed from FlightGear.

var M2FT = 3.2808399;
var NM2FT = 6076.115;
var R2D = 180 / math.pi;
var D2R = math.pi / 180;
var ENGINE = "mga-lessons 0.2.0";

var lessonsN = props.globals.getNode("/sim/mga-lessons", 1);
var defs = {};          # id -> lesson definition
var order = [];         # ids in menu order
var st = nil;           # the running lesson
var lastResult = nil;   # hash of the last finished lesson (for the coach window)

var norm180 = func(a) {
    while (a > 180) a -= 360;
    while (a <= -180) a += 360;
    return a;
};
var setting = func(name, dflt) {
    var v = lessonsN.getValue(name);
    return v == nil ? dflt : v;
};
var exportDir = func { return getprop("/sim/fg-home") ~ "/Export/mga-lessons"; };

# --------------------------------------------------------------- lesson files

var readLesson = func(path) {
    var n = io.read_properties(path);
    if (n == nil) return nil;
    var id = n.getValue("id");
    if (id == nil or id == "") return nil;
    var d = {id: id, path: path, version: n.getValue("version") or 1, title: n.getValue("title") or id,
             type: n.getValue("type") or "pattern", brief: n.getValue("brief") or "",
             airport: n.getValue("airport") or "", match: [], criteria: [],
             pattern: {direction: "left", tpa: 1000, aim: 1000, glidepath: 3.0, finalLow: 50, finalHigh: 500},
             gear: nil, spec: {limitSink: nil, aircraft: ""},
             hold: {duration: 600, alt: 0, hdg: 0, ias: 0},
             auto: {rpmProp: "/rotors/main/rpm", rpm100: 0, aim: 500, flare: 40, level: 8, powerOff: []},
             xc: {alt: 0, gs: 100, departNm: 2, descentNm: 10, passNm: 1, land: 1, wps: []},
             ap: {nav: 0, freq: 0, ident: "", crs: 0, rwy: "", tdze: 0, da: 0, faf: 0, gsDeg: 3.0, missedClimb: 300},
             maxMin: n.getValue("max-minutes")};
    foreach (var m; n.getChildren("aircraft-match")) append(d.match, m.getValue());
    var p = n.getNode("pattern");
    if (p != nil) {
        d.pattern.direction = p.getValue("direction") or "left";
        d.pattern.tpa = p.getValue("tpa-agl-ft") or 1000;
        d.pattern.aim = p.getValue("aim-point-ft");
        if (d.pattern.aim == nil) d.pattern.aim = 1000;
        d.pattern.glidepath = p.getValue("glidepath-deg") or 3.0;
        if (p.getValue("final-window-low-ft") != nil) d.pattern.finalLow = p.getValue("final-window-low-ft");
        if (p.getValue("final-window-high-ft") != nil) d.pattern.finalHigh = p.getValue("final-window-high-ft");
    }
    # The plane's own wheels (fleet lessons): which /gear/gear[n] is the nose or tail wheel and which are the mains.
    var gn = n.getNode("gear");
    if (gn != nil) {
        d.gear = {type: gn.getValue("type") or "tricycle", nose: gn.getValue("nose"), tail: gn.getValue("tail"), mains: []};
        foreach (var m; gn.getChildren("main")) append(d.gear.mains, m.getValue());
    }
    # Published numbers the coach quotes (fleet lessons, written by launcher/fleet-specs/make_fleet_files.py)
    var sp = n.getNode("spec");
    if (sp != nil) {
        d.spec.limitSink = sp.getValue("limit-sink-fpm");
        d.spec.aircraft = sp.getValue("aircraft") or "";
    }
    var h = n.getNode("hold");
    if (h != nil) {
        d.hold.duration = h.getValue("duration-s") or 600;
        d.hold.alt = h.getValue("altitude-ft") or 0;
        d.hold.hdg = h.getValue("heading-deg") or 0;
        d.hold.ias = h.getValue("airspeed-kt") or 0;
    }
    var a = n.getNode("autorotation");
    if (a != nil) {
        d.auto.rpmProp = a.getValue("rotor-rpm-property") or d.auto.rpmProp;
        d.auto.rpm100 = a.getValue("rotor-rpm-100-percent") or 0;
        if (a.getValue("aim-point-ft") != nil) d.auto.aim = a.getValue("aim-point-ft");
        d.auto.flare = a.getValue("flare-agl-ft") or 40;
        d.auto.level = a.getValue("level-agl-ft") or 8;
        foreach (var w; a.getChildren("power-off-when"))
            append(d.auto.powerOff, {prop: w.getValue("property"), equals: w.getValue("equals") or 0});
    }
    var x = n.getNode("crosscountry");
    if (x != nil) {
        d.xc.alt = x.getValue("cruise-altitude-ft") or 0;
        d.xc.gs = x.getValue("groundspeed-kt") or 100;
        d.xc.departNm = x.getValue("departure-nm") or 2;
        d.xc.descentNm = x.getValue("descent-nm") or 10;
        d.xc.passNm = x.getValue("passage-nm") or 1;
        if (x.getValue("land") != nil) d.xc.land = x.getValue("land") ? 1 : 0;
        foreach (var w; x.getChildren("waypoint"))
            append(d.xc.wps, {icao: w.getValue("airport") or "", name: w.getValue("name") or (w.getValue("airport") or "?"),
                              lat: w.getValue("lat"), lon: w.getValue("lon")});
    }
    var ap = n.getNode("approach");
    if (ap != nil) {
        d.ap.nav = ap.getValue("nav-index") or 0;
        d.ap.freq = ap.getValue("frequency-mhz") or 0;
        d.ap.ident = ap.getValue("ident") or "";
        d.ap.crs = ap.getValue("course-deg") or 0;
        d.ap.rwy = ap.getValue("runway") or "";
        d.ap.tdze = ap.getValue("tdze-ft") or 0;
        d.ap.da = ap.getValue("da-ft") or 0;
        d.ap.faf = ap.getValue("faf-altitude-ft") or 0;
        d.ap.missedClimb = ap.getValue("missed-climb-ft") or 300;
        d.ap.gsDeg = ap.getValue("glideslope-deg") or 3.0;
    }
    var cs = n.getNode("criteria");
    if (cs != nil) foreach (var c; cs.getChildren("criterion")) {
        var kind = c.getValue("kind") or "report";
        var graded = c.getValue("graded");
        append(d.criteria, {
            id: c.getValue("id") or ("c" ~ size(d.criteria)), label: c.getValue("label") or "",
            kind: kind, phase: c.getValue("phase") or "", metric: c.getValue("metric") or "",
            unit: c.getValue("unit") or "", target: c.getValue("target"),
            targetFrom: c.getValue("target-from") or "", low: c.getValue("low") or 0,
            high: c.getValue("high") or 0, passFraction: c.getValue("pass-fraction") or 0.9,
            min: c.getValue("min"), max: c.getValue("max"),
            weight: c.getValue("weight") == nil ? 1 : c.getValue("weight"),
            whenMeasured: c.getValue("when-measured") ? 1 : 0,
            graded: (kind == "report") ? 0 : (graded == nil ? 1 : (graded ? 1 : 0)),
            source: c.getValue("source") or ""});
    }
    return d;
};

var scanDir = func(dir) {
    var files = directory(dir);
    if (files == nil) return;
    foreach (var f; sort(files, cmp)) {
        if (size(f) < 5 or substr(f, size(f) - 4) != ".xml") continue;
        var err = [];
        var d = call(readLesson, [dir ~ "/" ~ f], nil, nil, err);
        if (size(err) or d == nil) {
            logprint(LOG_ALERT, "mga-lessons: skipped ", dir, "/", f, size(err) ? ": " ~ err[0] : "");
            continue;
        }
        if (!contains(defs, d.id)) append(order, d.id);
        defs[d.id] = d;
    }
};

# Built-in lessons, then your own from $FG_HOME/Export/mga-lessons/lessons (same id replaces).
var loadLessons = func(base) {
    defs = {}; order = [];
    scanDir(base ~ "/lessons");
    scanDir(base ~ "/lessons/fleet");      # one pattern lesson per fleet plane (launcher/fleet-specs)
    scanDir(exportDir() ~ "/lessons");
    lessonsN.setIntValue("count", size(order));
    forindex (var i; order) lessonsN.getNode("list", 1).getChild("lesson", i, 1).setValue(order[i]);
};

# --------------------------------------------------------------- reading the aircraft

var readState = func {
    var t = getprop("/sim/time/elapsed-sec") or 0;
    var ias = getprop("/instrumentation/airspeed-indicator/indicated-speed-kt");
    if (ias == nil) ias = getprop("/velocities/airspeed-kt") or 0;
    var vn = getprop("/velocities/speed-north-fps") or 0;
    var ve = getprop("/velocities/speed-east-fps") or 0;
    var gsKt = math.sqrt(vn * vn + ve * ve) * 0.592484;
    var hdg = getprop("/orientation/heading-deg") or 0;
    var g = func(i) { var w = getprop("/gear/gear[" ~ i ~ "]/wow"); return w == nil ? 0 : (w ? 1 : 0); };
    var noseIdx = setting("nose-gear", 0);
    var mainA = setting("main-gear-a", 1);
    var mainB = setting("main-gear-b", 2);
    var gd = (st != nil) ? st.def.gear : nil;
    if (gd != nil) {
        # a fleet lesson knows its plane's wheels; for a tailwheel plane "nose" is the tail wheel
        noseIdx = gd.type == "tailwheel" ? (gd.tail == nil ? -1 : gd.tail) : (gd.nose == nil ? -1 : gd.nose);
        if (size(gd.mains) >= 2) { mainA = gd.mains[0]; mainB = gd.mains[1]; }
    }
    var az = getprop("/accelerations/pilot/z-accel-fps_sec");
    return {t: t, ias: ias, gs: gsKt, hdg: hdg, hdgMag: getprop("/orientation/heading-magnetic-deg") or hdg,
            track: gsKt > 2 ? math.atan2(ve, vn) * R2D : hdg,
            altFt: getprop("/position/altitude-ft") or 0, agl: getprop("/position/altitude-agl-ft") or 0,
            vsFpm: (getprop("/velocities/vertical-speed-fps") or 0) * 60,
            roll: getprop("/orientation/roll-deg") or 0, pitch: getprop("/orientation/pitch-deg") or 0,
            nose: noseIdx < 0 ? 0 : g(noseIdx), mains: g(mainA) or g(mainB), anyWow: g(0) or g(1) or g(2) or g(3) or g(4) or g(5),
            nz: az == nil ? nil : -az / 32.174,
            pos: geo.aircraft_position()};
};

# Length of the longest of the lesson's aircraft-match prefixes that /sim/aircraft starts with (0: none).
var matchLength = func(d) {
    var id = string.lc(getprop("/sim/aircraft") or "");
    var best = 0;
    foreach (var m; d.match) {
        var lm = string.lc(m);
        if (size(id) >= size(lm) and substr(id, 0, size(lm)) == lm and size(lm) > best) best = size(lm);
    }
    return best;
};

# The pattern lesson written for the plane you're flying: the most specific match wins, so the Archer
# gets its own lesson rather than the Warrior's broader "pa28" one. nil when none matches.
var lessonForAircraft = func(type = "pattern") {
    var best = nil; var bestLen = 0;
    foreach (var id; order) {
        var d = defs[id];
        if (d.type != type) continue;
        var l = matchLength(d);
        if (l > bestLen) { best = id; bestLen = l; }
    }
    return best;
};

var aircraftMatches = func(d) {
    if (!size(d.match)) return 1;
    var id = string.lc(getprop("/sim/aircraft") or "");
    foreach (var m; d.match) {
        var lm = string.lc(m);
        if (size(id) >= size(lm) and substr(id, 0, size(lm)) == lm) return 1;
    }
    return 0;
};

# --------------------------------------------------------------- runway frame

# Pick the runway we're rolling on: nearest airport's runway end whose heading matches ours and
# whose centerline we're on.
var pickRunway = func(s) {
    var apt = airportinfo();
    if (apt == nil) return nil;
    var best = nil;
    foreach (var rid; keys(apt.runways)) {
        var r = apt.runways[rid];
        if (math.abs(norm180(s.hdg - r.heading)) > 25) continue;
        var thr = geo.Coord.new().set_latlon(r.lat, r.lon);
        var d = thr.distance_to(s.pos);
        var rel = (thr.course_to(s.pos) - r.heading) * D2R;
        var x = d * math.cos(rel); var y = d * math.sin(rel);
        if (x < -150 or x > r.length + 150 or math.abs(y) > r.width / 2 + 40) continue;
        if (best == nil or math.abs(y) < best.y) best = {id: rid, r: r, y: math.abs(y)};
    }
    if (best == nil) return nil;
    var r = best.r;
    return {icao: apt.id, name: apt.name, id: best.id, lat: r.lat, lon: r.lon, heading: r.heading,
            length: r.length, width: r.width, fieldFt: apt.elevation * M2FT,
            thr: geo.Coord.new().set_latlon(r.lat, r.lon)};
};

# x along the runway from the threshold (m, + toward the far end), y across (m, + right of centerline)
var rwyXY = func(rw, pos) {
    var d = rw.thr.distance_to(pos);
    if (d < 0.01) return [0, 0];
    var rel = (rw.thr.course_to(pos) - rw.heading) * D2R;
    return [d * math.cos(rel), d * math.sin(rel)];
};

# --------------------------------------------------------------- running a lesson

var addSample = func(key, v, dt) {
    if (v == nil) return;
    if (!contains(st.series, key)) st.series[key] = [];
    append(st.series[key], [v, dt]);
};
var setMetric = func(k, v) { st.metrics[k] = v; lessonsN.setValue("live/" ~ k, v); };
var phaseTo = func(p, tip = nil) {
    st.phase = p;
    lessonsN.setValue("phase", p);
    append(st.phaseLog, [p, st.lastS == nil ? 0 : st.lastS.t - st.t0]);
    logprint(LOG_INFO, "mga-lessons: ", st.def.id, " phase ", p);
    if (tip != nil) say(tip, 4);
};
var say = func(text, secs = 3) {
    st.cueText = text;
    lessonsN.setValue("cue", text);
    if (setting("popups", 1)) gui.popupTip(text, secs);
};

var start = func(id) {
    if (st != nil) stop("replaced");
    if (id == "pattern" or id == "fleet") {
        var pick = lessonForAircraft("pattern");
        if (pick == nil) { gui.popupTip("mga-lessons: no pattern lesson is written for " ~ (getprop("/sim/aircraft") or "this aircraft"), 5); return; }
        id = pick;
    }
    if (!contains(defs, id)) { gui.popupTip("mga-lessons: no lesson called " ~ id, 4); return; }
    var d = defs[id];
    st = {def: d, phase: "armed", t0: getprop("/sim/time/elapsed-sec") or 0, lastS: nil,
          series: {}, metrics: {}, phaseLog: [], notes: [], cueText: "", cueKey: nil, cueSince: 0,
          cueShown: -100, outcome: nil, rw: nil, tpaFt: nil, aimM: nil, hist: [],
          startedUtc: utcStamp(), aircraftWarn: !aircraftMatches(d),
          liftT: nil, downT: nil, abeam: 0, lowest: nil, tdT: nil, slowT: nil, airSince: nil,
          bounces: 0, peakNz: nil, target: nil, tHold: nil, vsS: 0, turnS: 0, turnSum: 0, vsSum: 0,
          prevHdg: nil, cueLog: [], turnFrom: nil};
    lessonsN.setValue("active", id);
    lessonsN.setValue("title", d.title);
    lessonsN.setValue("phase", "armed");
    lessonsN.removeChild("live", 0);
    lessonsN.setIntValue("cue-count", 0);
    if (st.aircraftWarn)
        append(st.notes, "This lesson is written for " ~ d.match[0] ~ "; you are flying " ~ (getprop("/sim/aircraft") or "?") ~ ". Its speeds may not fit.");
    if (d.type == "hold") holdStart();
    else say(d.title ~ ": " ~ d.brief, 8);
    if (d.type == "crosscountry") xcStart();
    if (d.type == "approach") apStart();
    if (d.type == "autorotation") { st.entryT = nil; st.termT = nil; st.recovered = 0; st.rpmLow = nil; st.rpmHigh = nil;
                                    st.flareSaid = 0; st.levelSaid = 0; st.hoverSince = nil; st.aimPos = nil; }
    if (!timer.isRunning) timer.start();
    logprint(LOG_INFO, "mga-lessons: started ", id, " (", d.type, ")");
};

var stop = func(why = "stopped") {
    if (st == nil) return;
    timer.stop();
    if (st.outcome == nil) st.outcome = why;
    var err = [];
    call(finish, [], nil, nil, err);
    if (size(err)) logprint(LOG_ALERT, "mga-lessons: could not grade: ", err[0], " line ", err[2] or "?");
    st = nil;
    lessonsN.setValue("active", "");
    lessonsN.setValue("phase", "");
};

var utcStamp = func {
    return sprintf("%04d-%02d-%02dT%02d:%02d:%02dZ", getprop("/sim/time/utc/year") or 0, getprop("/sim/time/utc/month") or 0,
                   getprop("/sim/time/utc/day") or 0, getprop("/sim/time/utc/hour") or 0,
                   getprop("/sim/time/utc/minute") or 0, getprop("/sim/time/utc/second") or 0);
};

var tick = func {
    if (st == nil) return;
    var s = readState();
    var dt = st.lastS == nil ? 0 : s.t - st.lastS.t;
    if (dt < 0 or dt > 2) dt = 0;          # pause, replay or reset
    append(st.hist, [s.t, s.vsFpm, s.altFt, s.nz]);
    while (size(st.hist) and st.hist[0][0] < s.t - 3) st.hist = subvec(st.hist, 1);
    if (st.def.type == "hold") holdTick(s, dt);
    elsif (st.def.type == "autorotation") autoTick(s, dt);
    elsif (st.def.type == "crosscountry") xcTick(s, dt);
    elsif (st.def.type == "approach") apTick(s, dt);
    else patternTick(s, dt);
    if (st == nil) return;                 # the lesson finished in this tick
    st.lastS = s;
    if (st != nil and s.t - st.t0 > (st.def.maxMin != nil ? st.def.maxMin : setting("max-minutes", 45)) * 60) stop("timed out");
};

# --------------------------------------------------------------- pattern lesson

var patternTick = func(s, dt) {
    var d = st.def;
    var sgn = d.pattern.direction == "right" ? 1 : -1;     # which way the pattern turns
    if (st.phase == "armed") {
        if (s.mains and s.gs > setting("roll-start-kt", 15)) {
            var rw = pickRunway(s);
            if (rw == nil) {
                if (s.t - st.cueShown > 10) { st.cueShown = s.t; say("Line up on a runway centerline to start the pattern lesson", 4); }
                return;
            }
            st.rw = rw;
            st.tpaFt = rw.fieldFt + d.pattern.tpa;
            st.aimM = d.pattern.aim / M2FT;
            setMetric("runway", rw.icao ~ " " ~ rw.id);
            if (d.airport != "" and string.uc(d.airport) != string.uc(rw.icao))
                append(st.notes, "Flown at " ~ rw.icao ~ " runway " ~ rw.id ~ " instead of " ~ d.airport ~ ".");
            var vy = critTarget("climb", "ias-kt", nil);
            phaseTo("takeoff", sprintf("Runway %s: climb at %s, pattern altitude %d ft MSL (%d AGL), %s traffic",
                    rw.id, vy == nil ? "your best-rate speed" : sprintf("Vy %d KIAS", vy),
                    math.round(st.tpaFt / 10) * 10, d.pattern.tpa, d.pattern.direction));
        }
        return;
    }
    var rw = st.rw;
    var xy = rwyXY(rw, s.pos);
    var x = xy[0]; var y = xy[1];
    var r = norm180(s.track - rw.heading);
    var above = s.altFt - rw.fieldFt;                      # height above the field
    lessonsN.setValue("live/above-field-ft", above);
    lessonsN.setValue("live/x-ft", x * M2FT);
    lessonsN.setValue("live/y-ft", y * M2FT);

    if (st.phase == "takeoff") {
        if (!s.mains and !s.nose) {
            if (st.liftT == nil) st.liftT = s.t;
            if (s.t - st.liftT > 2) { setMetric("liftoff-ias-kt", s.ias); phaseTo("departure"); }
        } else st.liftT = nil;
        return;
    }
    # climb window: 200 ft above the field to 300 ft below pattern altitude, while climbing
    if ((st.phase == "departure" or st.phase == "crosswind") and above >= 200 and above <= d.pattern.tpa - 300 and s.vsFpm > 0) {
        addSample("climb:ias-kt", s.ias, dt);
        coachBand("Climb", s.ias, liveTarget("climb", "ias-kt"), "kt");
    }
    if (st.phase == "departure") {
        # the turn starts where the track first leaves the runway heading by 15 deg toward the
        # pattern side, and counts once it reaches 45 deg (a wobble that comes back doesn't count)
        if (sgn * r > 15 and above > 200) {
            if (st.turnFrom == nil) st.turnFrom = [above, x];
        } elsif (sgn * r < 10) st.turnFrom = nil;
        if (st.turnFrom != nil and sgn * r > 45) {
            setMetric("crosswind-turn-below-tpa-ft", st.turnFrom[0] - d.pattern.tpa);
            setMetric("crosswind-turn-past-end-ft", (st.turnFrom[1] - rw.length) * M2FT);
            phaseTo("crosswind");
        }
    } elsif (st.phase == "crosswind") {
        if (math.abs(r) > 150) {
            st.downT = s.t;
            phaseTo("downwind", sprintf("Downwind: hold %d ft MSL. Abeam your aim point, start down", math.round(st.tpaFt / 10) * 10));
        }
    } elsif (st.phase == "downwind") {
        if (s.t - st.downT > 10 and x > st.aimM) {
            addSample("downwind:alt-above-field-ft", above, dt);
            addSample("downwind:ias-kt", s.ias, dt);
            setMetric("downwind-offset-ft", math.abs(y) * M2FT);
            coachBand("Downwind", above, d.pattern.tpa, "ft");
        }
        if (x <= st.aimM and !st.abeam) { st.abeam = 1; say("Abeam the aim point: power back, start the descent", 3); }
        if (math.abs(r) < 135 and sgn * r < 0) phaseTo("base");
    } elsif (st.phase == "base") {
        if (math.abs(r) < 30) {
            var vf = critTarget("final", "ias-kt", nil);
            phaseTo("final", sprintf("Final: %s, aim %s", vf == nil ? "hold a steady approach speed" : sprintf("%d KIAS", vf),
                    d.pattern.aim == 1000 ? "for the 1,000-ft markers" : sprintf("%d ft past the threshold", d.pattern.aim)));
            st.lowest = above;
        }
    } elsif (st.phase == "final") {
        if (st.lowest == nil or above < st.lowest) st.lowest = above;
        if (above <= d.pattern.finalHigh and above >= d.pattern.finalLow) {
            addSample("final:ias-kt", s.ias, dt);
            # angle above the aim point, against a 3-degree visual path (KEZM's PAPIs are 3.00 deg)
            var dist = st.aimM - x;
            var pathDev = dist > 30 ? math.atan2(above / M2FT, dist) * R2D - d.pattern.glidepath : nil;
            if (pathDev != nil) addSample("final:path-dev-deg", pathDev, dt);
            lessonsN.setValue("live/path-dev-deg", pathDev == nil ? 0 : pathDev);
            var fc = critBand("final", "ias-kt");
            var sc = bandCue("Final", s.ias, liveTarget("final", "ias-kt"), fc == nil ? -5 : fc.low, fc == nil ? 10 : fc.high, "kt", nil);
            if (sc == nil and pathDev != nil and above >= 150) sc = pathCue(pathDev, dist * M2FT);
            cue(sc);
            if (above <= 300 and !contains(st.metrics, "final-300-centerline-ft")) setMetric("final-300-centerline-ft", y * M2FT);
        }
        if (s.vsFpm > 300 and above > st.lowest + 100 and !s.mains) {
            append(st.notes, "Go-around flown: no landing to grade. Good call if the approach wasn't stable.");
            st.outcome = "go-around";
            stop("go-around");
            return;
        }
        if (s.nose and !s.mains and (d.gear == nil or d.gear.type != "tailwheel") and !contains(st.metrics, "nose-wheel-first")) setMetric("nose-wheel-first", 1);
        var tailwheel = d.gear != nil and d.gear.type == "tailwheel";
        if (s.mains or (tailwheel and s.nose)) {
            if (!contains(st.metrics, "nose-wheel-first")) setMetric("nose-wheel-first", 0);
            if (tailwheel) setMetric("tail-wheel-first", (s.nose and !s.mains) ? 1 : 0);
            touchdown(s, x, y);
            phaseTo("rollout");
        }
    } elsif (st.phase == "rollout") {
        if (s.mains or s.nose) {
            if (st.airSince != nil) {
                if (s.t - st.airSince > 0.3) st.bounces += 1;
                st.airSince = nil;
            }
        } elsif (st.airSince == nil) st.airSince = s.t;
        if (st.airSince != nil and s.t - st.airSince > 5) {
            append(st.notes, "Touch-and-go: the landing is graded up to the touchdown.");
            stop("touch-and-go");
            return;
        }
        if (s.t - st.tdT <= 1.5 and s.nz != nil and (st.peakNz == nil or s.nz > st.peakNz)) st.peakNz = s.nz;
        if (s.gs < 8) {
            if (st.slowT == nil) st.slowT = s.t;
            if (s.t - st.slowT > 2) stop("complete");     # FDLAS closes its landing at 10 kt; give it time
        }
    }
};

var touchdown = func(s, x, y) {
    var sink = 0; var n = 0;
    foreach (var h; st.hist) if (h[0] >= s.t - 0.5 and h[0] < s.t) { sink += h[1]; n += 1; }
    st.tdT = s.t;
    st.bounces = 0;
    st.airSince = nil;
    st.peakNz = s.nz;
    setMetric("touchdown-past-aim-ft", (x - st.aimM) * M2FT);
    setMetric("touchdown-centerline-ft", y * M2FT);
    setMetric("touchdown-drift-deg", math.abs(norm180(s.track - s.hdg)));
    setMetric("touchdown-sink-fpm", n ? -sink / n : nil);
    setMetric("touchdown-ias-kt", s.ias);
    setMetric("touchdown-pitch-deg", s.pitch);
    var past = (x - st.aimM) * M2FT;
    var sk = n ? -sink / n : nil;
    var lim = st.def.spec.limitSink;
    say(sprintf("Touchdown %d ft %s the aim point%s", math.abs(past), past >= 0 ? "past" : "short of",
                sk == nil ? "" : (lim == nil ? sprintf(", %d ft/min", sk) :
                                  sprintf(", %d ft/min (%d%% of the gear's %d ft/min design limit)", sk, sk / lim * 100, lim))), 4);
};

# use FDLAS's landing numbers when its monitor is loaded (same landing, finer sampling)
var takeFdlas = func {
    var n = props.globals.getNode("/sim/fdlas/last-landing");
    if (n == nil or st.tdT == nil) return 0;
    var t = n.getValue("sim-time-s");
    if (t == nil or math.abs(t - st.tdT) > 2) return 0;
    st.metrics["bounces"] = n.getValue("bounces");
    st.metrics["touchdown-peak-g"] = n.getValue("peak-nz-g");
    var sink = n.getValue("sink-rate-fpm");
    if (sink != nil) st.metrics["touchdown-sink-fpm"] = sink;
    if (n.getValue("nose-first")) st.metrics["nose-wheel-first"] = 1;
    return 1;
};

# a criterion's fixed target, for the live coach
var critTarget = func(phase, metric, dflt) {
    foreach (var c; st.def.criteria) if (c.phase == phase and c.metric == metric and c.target != nil) return c.target;
    return dflt;
};
# What the coach compares you with: the criterion's fixed number, or for a "your own steady value"
# criterion the median of what you've flown in that window so far (after 10 s of samples).
var liveTarget = func(phase, metric) {
    foreach (var c; st.def.criteria) {
        if (c.phase != phase or c.metric != metric or c.kind != "band") continue;
        if (c.target != nil) return c.target;
        if (c.targetFrom == "median") {
            var key = phase ~ ":" ~ metric;
            if (!contains(st.series, key)) return nil;
            var vals = []; var tsum = 0;
            foreach (var x; st.series[key]) { append(vals, x[0]); tsum += x[1]; }
            return tsum >= 10 ? median(vals) : nil;
        }
    }
    return nil;
};
var critBand = func(phase, metric) {
    foreach (var c; st.def.criteria) if (c.phase == phase and c.metric == metric and c.kind == "band" and c.graded) return c;
    return nil;
};

var coachBand = func(label, value, target, unit) {
    var c = critBand(st.phase == "crosswind" ? "climb" : (st.phase == "departure" ? "climb" : st.phase),
                     unit == "ft" ? "alt-above-field-ft" : "ias-kt");
    var low = c == nil ? -10 : c.low; var high = c == nil ? 10 : c.high;
    var trend = (unit == "ft" and st.lastS != nil) ? st.lastS.vsFpm : nil;
    cue(bandCue(label, value, target, low, high, unit, trend));
};

# show a cue in the window at once; pop it up once it has lasted 3 s, at most every 10 s
var cue = func(c) {
    var t = getprop("/sim/time/elapsed-sec") or 0;
    if (c == nil) { st.cueKey = nil; lessonsN.setValue("cue", ""); st.cueText = ""; return; }
    if (c.key != st.cueKey) { st.cueKey = c.key; st.cueSince = t; }
    st.cueText = c.text;
    lessonsN.setValue("cue", c.text);
    if (t - st.cueSince >= 3 and t - st.cueShown >= setting("cue-interval-s", 10)) {
        st.cueShown = t;
        if (size(st.cueLog) < 60) append(st.cueLog, {t: t - st.t0, phase: st.phase, cue: c.key, text: c.text});
        lessonsN.setIntValue("cue-count", size(st.cueLog));
        if (setting("popups", 1)) gui.popupTip(c.text, 3);
    }
};

# --------------------------------------------------------------- hold lesson

# The targets are taken once you're flying: airborne, above 40 KIAS, and 3 s after the start
# (so a lesson started at launch doesn't take the numbers of the first second of an in-air start).
var holdStart = func {
    st.phase = "settling";
    lessonsN.setValue("phase", "settling");
    say(st.def.title ~ ": " ~ st.def.brief, 6);
};
var holdCapture = func(s) {
    var h = st.def.hold;
    st.target = {alt: h.alt ? h.alt : math.round(s.altFt / 100) * 100,
                 hdg: h.hdg ? h.hdg : math.mod(math.round(s.hdgMag / 5) * 5, 360),
                 ias: h.ias ? h.ias : math.round(s.ias / 5) * 5};
    if (st.target.hdg == 0) st.target.hdg = 360;
    st.phase = "hold";
    st.vsS = s.vsFpm; st.turnS = 0; st.turnSum = 0; st.vsSum = 0; st.tHold = 0;
    st.prevHdg = s.hdgMag;
    lessonsN.setValue("phase", "hold");
    lessonsN.setValue("target/altitude-ft", st.target.alt);
    lessonsN.setValue("target/heading-deg", st.target.hdg);
    lessonsN.setValue("target/airspeed-kt", st.target.ias);
    setMetric("target-altitude-ft", st.target.alt);
    setMetric("target-heading-deg", st.target.hdg);
    setMetric("target-airspeed-kt", st.target.ias);
    if (s.agl < 500) append(st.notes, "Started below 500 ft AGL; this drill is meant for cruise.");
    say(sprintf("Hold %d ft, heading %03d, %d KIAS for %d min. Trim first.", st.target.alt, st.target.hdg,
                st.target.ias, st.def.hold.duration / 60), 6);
};

var holdTick = func(s, dt) {
    if (st.phase == "settling") {
        if (!s.mains and !s.nose and s.ias > 40 and s.t - st.t0 >= 3) holdCapture(s);
        return;
    }
    if (dt <= 0) return;
    var altDev = s.altFt - st.target.alt;
    var hdgDev = norm180(s.hdgMag - st.target.hdg);
    var iasDev = s.ias - st.target.ias;
    addSample("hold:alt-dev-ft", altDev, dt);
    addSample("hold:hdg-dev-deg", hdgDev, dt);
    addSample("hold:ias-dev-kt", iasDev, dt);
    # smoothed trends: vertical speed over ~5 s, heading change over ~10 s (deg/min)
    var dh = norm180(s.hdgMag - st.prevHdg);
    st.prevHdg = s.hdgMag;
    st.turnSum += dh;
    st.vsSum += s.vsFpm * dt;
    st.tHold += dt;
    var a5 = dt / (5 + dt); var a10 = dt / (10 + dt);
    st.vsS += a5 * (s.vsFpm - st.vsS);
    st.turnS += a10 * (dh / dt * 60 - st.turnS);
    lessonsN.setValue("live/alt-dev-ft", altDev);
    lessonsN.setValue("live/hdg-dev-deg", hdgDev);
    lessonsN.setValue("live/ias-dev-kt", iasDev);
    lessonsN.setValue("live/vs-trend-fpm", st.vsS);
    lessonsN.setValue("live/turn-trend-dpm", st.turnS);
    lessonsN.setValue("live/remaining-s", st.def.hold.duration - st.tHold);
    cue(holdCue(altDev, st.vsS, hdgDev, st.turnS, s.roll, iasDev));
    if (st.tHold >= st.def.hold.duration) stop("complete");
};

# --------------------------------------------------------------- autorotation lesson

# Rotor speed in percent of the flight manual's 100 %, or nil if the lesson file has no scale.
var rotorPct = func {
    var a = st.def.auto;
    var r = getprop(a.rpmProp);
    if (r == nil or !a.rpm100) return nil;
    return r / a.rpm100 * 100;
};
# Power is off when any of the lesson's power-off-when properties has its value.
var powerOff = func {
    foreach (var w; st.def.auto.powerOff) {
        var v = getprop(w.prop);
        if (v != nil and (v ? 1 : 0) == (w.equals ? 1 : 0)) return 1;
    }
    return 0;
};

# The landing area: the runway end ahead that lines up with the track (within 30 deg) and whose
# extended centerline we're nearest (so the right one of two parallel runways), a point
# aim-point-ft past its threshold. Nil when no runway of the nearest airport is ahead.
var pickLandingArea = func(s) {
    var apt = airportinfo();
    if (apt == nil) return nil;
    var best = nil;
    foreach (var rid; keys(apt.runways)) {
        var r = apt.runways[rid];
        if (math.abs(norm180(s.track - r.heading)) > 30) continue;
        var thr = geo.Coord.new().set_latlon(r.lat, r.lon);
        var d = thr.distance_to(s.pos);
        var rel = (thr.course_to(s.pos) - r.heading) * D2R;
        var x = d * math.cos(rel); var y = d * math.sin(rel);
        if (x > r.length or x < -6000 or math.abs(y) > 800) continue;
        # the one we're lined up with: least sideways offset (parallel runways), then nearest
        if (best == nil or math.abs(y) < best.y - 30 or (math.abs(y) < best.y + 30 and d < best.d))
            best = {id: rid, r: r, d: d, y: math.abs(y)};
    }
    if (best == nil) return nil;
    var r = best.r;
    return {icao: apt.id, name: apt.name, id: best.id, lat: r.lat, lon: r.lon, heading: r.heading,
            length: r.length, width: r.width, fieldFt: apt.elevation * M2FT,
            thr: geo.Coord.new().set_latlon(r.lat, r.lon)};
};

var autoTerminate = func(s, how) {
    st.termT = s.t;
    if (st.aimPos != nil) {
        var xy = rwyXY(st.rw, s.pos);
        var dx = (xy[0] - st.aimM) * M2FT; var dy = xy[1] * M2FT;
        setMetric("termination-from-point-ft", math.sqrt(dx * dx + dy * dy));
        setMetric("termination-past-point-ft", dx);
        setMetric("termination-centerline-ft", dy);
    }
    setMetric("termination", how);
    setMetric("termination-rotor-rpm-pct", rotorPct());
    setMetric("termination-groundspeed-kt", s.gs);
    setMetric("termination-pitch-deg", s.pitch);
    setMetric("termination-drift-deg", math.abs(norm180(s.track - s.hdg)));
    if (how == "touchdown") {
        var sink = 0; var n = 0;
        foreach (var h; st.hist) if (h[0] >= s.t - 0.5 and h[0] < s.t) { sink += h[1]; n += 1; }
        setMetric("touchdown-sink-fpm", n ? -sink / n : nil);
    }
    phaseTo("terminated");
    var m = st.metrics;
    say(contains(m, "termination-from-point-ft") ?
        sprintf("%s %d ft from the point", how == "touchdown" ? "Touchdown" : "Hover", m["termination-from-point-ft"]) :
        (how == "touchdown" ? "Touchdown" : "Stabilized hover"), 4);
};

var autoTick = func(s, dt) {
    var a = st.def.auto;
    var pct = rotorPct();
    if (pct != nil) lessonsN.setValue("live/rotor-rpm-pct", pct);
    if (st.phase == "armed") {
        if (s.anyWow or s.agl < 20) return;
        if (!powerOff()) return;
        # A rotor that isn't turning at flight speed (an in-air start of FlightGear's R22 begins
        # with the rotor stopped) is not an autorotation entry; wait for flight rotor speed.
        if (pct != nil and pct < 80) {
            if (s.t - st.cueShown > 10) { st.cueShown = s.t; say(sprintf("Rotor at %d%%: start the autorotation from powered flight", pct), 4); }
            return;
        }
        # entry
        st.entryT = s.t;
        st.rw = pickLandingArea(s);
        if (st.rw != nil) {
            st.aimM = a.aim / M2FT;
            st.aimPos = 1;
        } else append(st.notes, "No runway lined up ahead at the entry, so the landing point is not graded.");
        setMetric("entry-agl-ft", s.agl);
        setMetric("entry-ias-kt", s.ias);
        st.rpmLow = pct; st.rpmHigh = pct;
        phaseTo("entry", sprintf("Power off at %d ft AGL: lower the collective", s.agl));
        return;
    }
    if (st.phase == "terminated") {
        if (s.t - st.termT >= 3) stop("complete");
        return;
    }
    if (pct != nil) {
        if (st.rpmLow == nil or pct < st.rpmLow) st.rpmLow = pct;
        if (st.rpmHigh == nil or pct > st.rpmHigh) st.rpmHigh = pct;
        setMetric("rotor-rpm-lowest-pct", st.rpmLow);
        setMetric("rotor-rpm-highest-pct", st.rpmHigh);
    }
    var since = s.t - st.entryT;
    if (s.anyWow) { autoTerminate(s, "touchdown"); return; }
    if (!powerOff() and !st.recovered) {
        st.recovered = 1;
        setMetric("power-recovery-agl-ft", s.agl);
        phaseTo("recovery", "Power back: bring it to a hover");
    }
    if (st.recovered) {
        if (s.agl > 300 and s.vsFpm > 300) { stop("go-around"); return; }
        if (s.agl < 15 and s.gs < 3) {
            if (st.hoverSince == nil) st.hoverSince = s.t;
            elsif (s.t - st.hoverSince >= 2) autoTerminate(s, "hover");
        } else st.hoverSince = nil;
        return;
    }
    if (st.phase == "entry" and since >= 3) phaseTo("glide");
    if (st.phase == "glide") {
        if (s.agl <= a.flare) {
            setMetric("flare-ias-kt", s.ias);
            phaseTo("flare");
            say("Flare: aft cyclic to slow the descent and forward speed", 3);
            return;
        }
        addSample("glide:ias-kt", s.ias, dt);
        if (pct != nil) addSample("glide:rotor-rpm-pct", pct, dt);
        if (st.rw != nil) {
            var xy = rwyXY(st.rw, s.pos);
            lessonsN.setValue("live/to-point-ft", (st.aimM - xy[0]) * M2FT);
        }
        # coach: rotor speed first (it keeps the rotor flying), then airspeed
        var rb = critBand("glide", "rotor-rpm-pct");
        if (pct != nil and rb != nil and (pct < rb.target + rb.low or pct > rb.target + rb.high))
            cue({key: pct < rb.target + rb.low ? "nr-low" : "nr-high",
                 text: sprintf("Rotor %d%%: %s the collective", pct, pct < rb.target + rb.low ? "lower" : "raise")});
        else {
            var ib = critBand("glide", "ias-kt");
            if (ib != nil) cue(bandCue("Airspeed", s.ias, ib.target, ib.low, ib.high, "kt", nil));
        }
        return;
    }
    if (st.phase == "flare") {
        if (s.agl <= a.level and !st.levelSaid) {
            st.levelSaid = 1;
            setMetric("level-groundspeed-kt", s.gs);
            say("Level the skids, cushion with collective", 3);
        }
    }
};

# --------------------------------------------------------------- cross-country lesson

# Waypoints come from the lesson file: an airport (its reference point) or a lat/lon.
var xcStart = func {
    var x = st.def.xc;
    st.wps = []; st.leg = 0; st.tDep = nil; st.leveled = 0; st.passT = nil; st.cps = []; st.cumNm = [0];
    st.cpMinD = nil; st.cpMinT = nil;
    foreach (var w; x.wps) {
        var c = nil;
        if (w.lat != nil and w.lon != nil) c = geo.Coord.new().set_latlon(w.lat, w.lon);
        elsif (w.icao != "") {
            var a = airportinfo(w.icao);
            if (a != nil) { c = geo.Coord.new().set_latlon(a.lat, a.lon); w.elevFt = a.elevation * M2FT; }
        }
        if (c == nil) { append(st.notes, "Waypoint " ~ w.name ~ " was not found; the lesson can't run."); st.wps = []; break; }
        append(st.wps, {name: w.name, icao: w.icao, c: c, elevFt: contains(w, "elevFt") ? w.elevFt : nil});
    }
    for (var i = 1; i < size(st.wps); i += 1)
        append(st.cumNm, st.cumNm[i - 1] + st.wps[i - 1].c.distance_to(st.wps[i].c) / 1852);
    if (size(st.wps) >= 2) {
        var l = st.wps[0].c.distance_to(st.wps[size(st.wps) - 1].c) / 1852;
        lessonsN.setValue("target/route", st.wps[0].name ~ " to " ~ st.wps[size(st.wps) - 1].name);
        lessonsN.setValue("target/route-nm", st.cumNm[size(st.cumNm) - 1]);
    }
};

# where we are on leg i: along-track and cross-track (nm, + right of course) and the course
var xcLeg = func(i, pos) {
    var a = st.wps[i].c; var b = st.wps[i + 1].c;
    var crs = a.course_to(b);
    var dp = a.distance_to(pos) / 1852;
    var rel = (a.course_to(pos) - crs) * D2R;
    return {along: dp * math.cos(rel), xtk: dp * math.sin(rel), len: a.distance_to(b) / 1852, crs: crs};
};

var xcEta = func(i) { return st.tDep + (st.cumNm[i] - st.def.xc.departNm) / st.def.xc.gs * 3600; };

var xcTick = func(s, dt) {
    var x = st.def.xc;
    if (size(st.wps) < 2) { if (st.phase == "armed") { phaseTo("no-route"); stop("no route"); } return; }
    var last = size(st.wps) - 1;
    if (st.phase == "armed") {
        if (s.anyWow) return;
        var g = xcLeg(0, s.pos);
        if (g.along < x.departNm) return;
        st.tDep = s.t;
        setMetric("departure-time-s", s.t - st.t0);
        phaseTo("enroute", sprintf("Course set for %s: %d nm, ETA in %d min", st.wps[1].name,
                                   st.cumNm[1] - x.departNm, (st.cumNm[1] - x.departNm) / x.gs * 60));
        return;
    }
    if (st.phase == "arrival") {
        var dDest = st.wps[last].c.distance_to(s.pos) / 1852;
        if (!x.land) { stop("complete"); return; }
        if (s.anyWow and s.gs < 30) {
            if (dDest < 3) { setMetric("landed", 1); stop("complete"); }
            else { setMetric("landed", 0); append(st.notes, sprintf("Landed %.1f nm from %s.", dDest, st.wps[last].name)); stop("landed elsewhere"); }
        }
        return;
    }
    if (st.phase != "enroute") return;
    var g = xcLeg(st.leg, s.pos);
    var dNext = st.wps[st.leg + 1].c.distance_to(s.pos) / 1852;
    lessonsN.setValue("live/xtk-nm", g.xtk);
    lessonsN.setValue("live/next", st.wps[st.leg + 1].name);
    lessonsN.setValue("live/next-nm", dNext);
    lessonsN.setValue("live/next-eta-min", (xcEta(st.leg + 1) - s.t) / 60);
    # checkpoint passage: the closest point to it once within passage-nm, or abeam it
    # (along-track past the leg's end) when you never come that close
    var passed = 0; var pT = s.t; var pD = dNext;
    if (dNext <= x.passNm) {
        if (st.cpMinD == nil or dNext < st.cpMinD) { st.cpMinD = dNext; st.cpMinT = s.t; }
        elsif (dNext > st.cpMinD + 0.05) { passed = 1; pT = st.cpMinT; pD = st.cpMinD; }
    }
    # ... or landed on the last leg before passing the destination's reference point
    var landedThere = st.leg + 1 == last and s.anyWow and s.gs < 30;
    if (!passed and (g.along >= g.len or landedThere)) {
        passed = 1;
        if (st.cpMinD != nil) { pT = st.cpMinT; pD = st.cpMinD; }
    }
    if (passed) {
        st.cpMinD = nil; st.cpMinT = nil;
        var i = st.leg + 1;
        var late = (pT - xcEta(i)) / 60;
        dNext = pD;
        append(st.cps, {name: st.wps[i].name, eta_error_min: late, distance_nm: pD,
                        time_min: (pT - st.tDep) / 60});
        var worst = 0;
        foreach (var c; st.cps) if (math.abs(c.eta_error_min) > worst) worst = math.abs(c.eta_error_min);
        setMetric("checkpoint-eta-worst-min", worst);
        st.metrics["checkpoints"] = st.cps;
        st.passT = s.t;
        if (i == last) {
            phaseTo("arrival", sprintf("%s %s %.1f min %s ETA", st.wps[i].name, dNext <= x.passNm ? "reached" : "abeam",
                                       math.abs(late), late >= 0 ? "after" : "before"));
            return;
        }
        st.leg = i;
        say(sprintf("%s: %.1f min %s ETA. Next %s, %d nm", st.wps[i].name, math.abs(late), late >= 0 ? "after" : "before",
                    st.wps[i + 1].name, st.wps[i].c.distance_to(st.wps[i + 1].c) / 1852), 5);
        return;
    }
    addSample("enroute:xtk-nm", g.xtk, dt);
    var dDest = st.wps[last].c.distance_to(s.pos) / 1852;
    if (!st.leveled and math.abs(s.altFt - x.alt) <= 200) { st.leveled = 1; setMetric("level-at-nm", st.cumNm[st.leg] + g.along); }
    var cruising = st.leveled and dDest > x.descentNm;
    if (cruising) {
        addSample("cruise:alt-dev-ft", s.altFt - x.alt, dt);
        # course held: track against the leg's course, not in the first minute after a checkpoint turn
        if ((st.passT == nil or s.t - st.passT > 60) and s.gs > 30)
            addSample("cruise:trk-dev-deg", norm180(s.track - g.crs), dt);
    }
    # coach: off course first, then altitude in cruise
    var c = courseCue(g.xtk);
    if (c == nil and cruising) c = bandCue("Cruise", s.altFt, x.alt, -200, 200, "ft", s.vsFpm);
    cue(c);
};

# --------------------------------------------------------------- ILS approach lesson
#
# Reads the nav radio the pilot tuned; the lesson never tunes it (tuning and identifying is part of
# the task, FAA-S-ACS-8C IR.VI.B.S3). Phases:
#   armed         until the localizer is tuned, identified and alive with you heading inbound
#   intermediate  localizer flown before the glideslope (S9: CDI within 3/4 scale, airspeed)
#   final         glideslope intercept (needle within 1/4 scale) to the DA (S12)
#   decision      below the DA: continue to land (ends at the stop on the runway) or go missed
#                 (ends after climbing missed-climb-ft above the lowest point)

var apStart = func {
    var a = st.def.ap;
    st.apNav = "/instrumentation/nav[" ~ a.nav ~ "]/";
    st.apRw = nil; st.apLow = nil; st.apLostT = nil; st.apLocMax = 0; st.apGsMax = 0; st.apIasV = [];
    st.apLocMaxI = nil; st.apFinalT = nil; st.apMissed = 0; st.apTdT = nil; st.apVsSum = 0; st.apGsSum = 0; st.apDt = 0;
    var apt = airportinfo(st.def.airport);
    if (apt != nil and contains(apt.runways, a.rwy)) {
        var r = apt.runways[a.rwy];
        st.apRw = {icao: apt.id, name: apt.name, id: a.rwy, lat: r.lat, lon: r.lon, heading: r.heading,
                   length: r.length, width: r.width, fieldFt: apt.elevation * M2FT,
                   thr: geo.Coord.new().set_latlon(r.lat, r.lon)};
        st.rw = st.apRw;
    } else append(st.notes, "Runway " ~ a.rwy ~ " at " ~ st.def.airport ~ " was not found; the landing can't be measured.");
    lessonsN.setValue("target/frequency-mhz", a.freq);
    lessonsN.setValue("target/course-deg", a.crs);
    lessonsN.setValue("target/da-ft", a.da);
};

var apRadio = func {
    var p = st.apNav;
    var f = getprop(p ~ "frequencies/selected-mhz") or 0;
    var id = string.uc(getprop(p ~ "nav-id") or "");
    var want = string.uc(st.def.ap.ident);
    var clean = func(s) { var o = ""; for (var i = 0; i < size(s); i += 1) if (s[i] != `-`) o ~= chr(s[i]); return o; };
    return {tuned: math.abs(f - st.def.ap.freq) < 0.01, ident: id, identOk: want == "" or clean(id) == clean(want),
            inRange: getprop(p ~ "in-range") ? 1 : 0, gsInRange: getprop(p ~ "gs-in-range") ? 1 : 0,
            loc: getprop(p ~ "heading-needle-deflection-norm") or 0,
            gs: getprop(p ~ "gs-needle-deflection-norm") or 0, freq: f};
};

var apTick = func(s, dt) {
    var a = st.def.ap;
    var n = apRadio();
    var inbound = math.abs(norm180(s.hdgMag - a.crs)) <= 45;
    lessonsN.setValue("live/loc-norm", n.loc);
    lessonsN.setValue("live/gs-norm", n.gs);
    lessonsN.setValue("live/above-da-ft", s.altFt - a.da);
    if (st.phase == "armed") {
        if (!n.tuned) { cue({key: "tune", text: sprintf("Tune NAV%d to %.2f (%s) and set the course to %03d", a.nav + 1, a.freq, a.ident, a.crs)}); return; }
        if (!n.inRange) { cue({key: "range", text: sprintf("%s tuned, no signal yet: fly toward the localizer", a.ident)}); return; }
        if (!n.identOk) { cue({key: "ident", text: sprintf("NAV%d hears %s, not %s: check the frequency", a.nav + 1, n.ident, a.ident)}); return; }
        if (!inbound or math.abs(n.loc) >= 1 or s.anyWow) { cue(nil); return; }
        setMetric("tuned-identified", 1);
        phaseTo("intermediate", sprintf("%s identified, localizer alive. Hold %d ft to the glideslope", a.ident, a.faf));
        return;
    }
    # signal lost for 30 s ends the lesson
    if (!n.inRange and st.phase != "decision") {
        if (st.apLostT == nil) st.apLostT = s.t;
        elsif (s.t - st.apLostT > 30) { stop("lost the localizer"); return; }
        return;
    }
    st.apLostT = nil;
    if (st.phase == "intermediate") {
        # established once the needle is inside 3/4 scale; from then on it's graded
        if (st.apLocMaxI == nil and math.abs(n.loc) <= 0.75) st.apLocMaxI = 0;
        if (st.apLocMaxI != nil) {
            if (math.abs(n.loc) > st.apLocMaxI) st.apLocMaxI = math.abs(n.loc);
            setMetric("intermediate-loc-max", st.apLocMaxI);
            addSample("intermediate:ias-kt", s.ias, dt);
        }
        if (n.gsInRange and math.abs(n.gs) <= 0.25 and st.apLocMaxI != nil) {
            setMetric("gs-intercept-alt-dev-ft", s.altFt - a.faf);
            st.apFinalT = s.t;
            phaseTo("final", "On the glideslope: hold the needles and the speed to the DA");
            return;
        }
        var c = locCue(n.loc);
        if (c == nil and math.abs(s.altFt - a.faf) > 100)
            c = bandCue("Intercept altitude", s.altFt, a.faf, -100, 100, "ft", s.vsFpm);
        cue(c);
        return;
    }
    if (st.phase == "final") {
        if (math.abs(n.loc) > st.apLocMax) st.apLocMax = math.abs(n.loc);
        if (math.abs(n.gs) > st.apGsMax) st.apGsMax = math.abs(n.gs);
        setMetric("final-loc-max", st.apLocMax);
        setMetric("final-gs-max", st.apGsMax);
        addSample("final:ias-kt", s.ias, dt);
        st.apVsSum += s.vsFpm * dt; st.apGsSum += s.gs * dt; st.apDt += dt;
        append(st.apIasV, s.ias);
        if (s.altFt <= a.da) {
            setMetric("da-loc-norm", n.loc);
            setMetric("da-gs-norm", n.gs);
            setMetric("final-seconds", s.t - st.apFinalT);
            if (st.apDt > 0) {
                setMetric("final-mean-vs-fpm", st.apVsSum / st.apDt);
                # descent the glideslope needs at your groundspeed: gs (kt) x 6076/60 x tan(glideslope)
                setMetric("glideslope-vs-fpm", -st.apGsSum / st.apDt * NM2FT / 60 * math.tan(a.gsDeg * D2R));
            }
            st.apLow = s.altFt;
            phaseTo("decision", "Minimums");
            return;
        }
        var c = locCue(n.loc);
        if (c == nil) c = gsCue(n.gs);
        if (c == nil and size(st.apIasV) > 50) {
            var med = median(st.apIasV);
            c = bandCue("Approach speed", s.ias, med, -10, 10, "kt", nil);
        }
        cue(c);
        return;
    }
    if (st.phase == "decision") {
        if (st.apLow == nil or s.altFt < st.apLow) st.apLow = s.altFt;
        setMetric("lowest-below-da-ft", a.da - st.apLow);
        cue(nil);
        if (!st.apMissed and !s.anyWow and s.altFt > st.apLow + 50 and s.vsFpm > 200) {
            st.apMissed = 1;
            setMetric("went-missed", 1);
            say("Going missed", 3);
        }
        if (st.apMissed and s.altFt >= st.apLow + a.missedClimb) { stop("complete"); return; }
        if (!st.apMissed and s.anyWow) {
            if (st.apTdT == nil) {
                st.apTdT = s.t;
                setMetric("went-missed", 0);
                if (st.apRw != nil) {
                    var xy = rwyXY(st.apRw, s.pos);
                    setMetric("touchdown-past-threshold-ft", xy[0] * M2FT);
                    setMetric("touchdown-centerline-ft", xy[1] * M2FT);
                    if (xy[0] < 0 or xy[0] > st.apRw.length or math.abs(xy[1]) > st.apRw.width / 2) {
                        append(st.notes, "Touched down off the runway.");
                        stop("off the runway"); return;
                    }
                }
            }
            if (s.gs < 30) { stop("complete"); return; }
        }
    }
};

var apTarget = func {
    var a = st.def.ap;
    return {navaid: a.ident, frequency_mhz: a.freq, course_deg: a.crs, decision_altitude_ft: a.da,
            tdze_ft: a.tdze, glideslope_intercept_altitude_ft: a.faf};
};

# --------------------------------------------------------------- grading and the result file

var xcTarget = func {
    var r = [];
    forindex (var i; st.wps) append(r, {name: st.wps[i].name, airport: st.wps[i].icao, nm_from_start: st.cumNm[i]});
    return {route: r, cruise_altitude_ft: st.def.xc.alt, planned_groundspeed_kt: st.def.xc.gs};
};

var finish = func {
    var d = st.def;
    if (d.type == "hold" and st.tHold != nil and st.tHold > 0) {
        st.metrics["mean-vs-fpm"] = st.vsSum / st.tHold;
        st.metrics["mean-turn-dpm"] = st.turnSum / (st.tHold / 60);
    }
    var fdlasUsed = d.type == "pattern" ? takeFdlas() : 0;
    if (d.type == "pattern" and !fdlasUsed and st.tdT != nil) {
        st.metrics["bounces"] = st.bounces;
        st.metrics["touchdown-peak-g"] = st.peakNz;
    }
    # landing rate against the plane's gear design limit (fleet lessons carry it in <spec>)
    if (d.spec.limitSink != nil and contains(st.metrics, "touchdown-sink-fpm") and st.metrics["touchdown-sink-fpm"] != nil) {
        st.metrics["limit-sink-fpm"] = d.spec.limitSink;
        st.metrics["touchdown-sink-pct-of-limit"] = st.metrics["touchdown-sink-fpm"] / d.spec.limitSink * 100;
    }
    var results = [];
    foreach (var c; d.criteria) {
        var r = {id: c.id, label: c.label, kind: c.kind, graded: c.graded, unit: c.unit, weight: c.weight,
                 source: c.source, pass: 0, score: 0, value: nil, target: nil, min: nil, max: nil,
                 fraction: nil, samples: nil, mean: nil, lowest: nil, highest: nil};
        if (c.kind == "band") {
            var smp = contains(st.series, c.phase ~ ":" ~ c.metric) ? st.series[c.phase ~ ":" ~ c.metric] : [];
            var target = c.target;
            if (c.targetFrom == "tpa") target = d.pattern.tpa;
            elsif (c.targetFrom == "median") {
                var vals = [];
                foreach (var x; smp) append(vals, x[0]);
                target = median(vals);
            }
            var b = evalBand(smp, target, c.low, c.high, c.passFraction);
            r.pass = b.pass; r.score = b.score; r.value = b.mean; r.target = b.target; r.min = b.min; r.max = b.max;
            r.fraction = b.fraction; r.samples = b.n; r.mean = b.mean; r.lowest = b.lowest; r.highest = b.highest;
            r.passFraction = c.passFraction;
        } else {
            var v = contains(st.metrics, c.metric) ? st.metrics[c.metric] : nil;
            r.value = v; r.min = c.min; r.max = c.max;
            if (c.kind == "event" and v == nil and c.whenMeasured) { r.graded = 0; r.pass = 1; r.score = nil; }
            elsif (c.kind == "event") { var e = evalEvent(v, c.min, c.max); r.pass = e.pass; r.score = e.score; }
            else { r.pass = 1; r.score = nil; }
        }
        append(results, r);
    }
    var tot = total(results);
    var rw = st.rw;
    var res = {
        schema: SCHEMA, engine: ENGINE,
        lesson: {id: d.id, version: d.version, title: d.title, type: d.type},
        pilot: getprop("/sim/multiplay/callsign") or "",
        aircraft: {id: getprop("/sim/aircraft") or "", description: getprop("/sim/description") or "",
                   matches_lesson: jb(!st.aircraftWarn)},
        simulator: {name: "FlightGear", version: getprop("/sim/version/flightgear") or ""},
        airport: d.type == "crosscountry" ? (size(st.wps) ? {icao: st.wps[0].icao, destination: st.wps[size(st.wps) - 1].icao} : nil) :
                 (rw == nil ? nil : (d.type == "approach" ? {icao: rw.icao, runway: rw.id, field_elevation_ft: rw.fieldFt} :
                                    (d.type == "autorotation" ?
                                    {icao: rw.icao, runway: rw.id, field_elevation_ft: rw.fieldFt,
                                     landing_point_past_threshold_ft: d.auto.aim} :
                                    {icao: rw.icao, runway: rw.id, field_elevation_ft: rw.fieldFt,
                                     pattern_altitude_msl_ft: st.tpaFt, direction: d.pattern.direction}))),
        target: d.type == "hold" ? {altitude_ft: st.target.alt, heading_deg: st.target.hdg, airspeed_kt: st.target.ias} :
                (d.type == "crosscountry" ? xcTarget() : (d.type == "approach" ? apTarget() : nil)),
        started_utc: st.startedUtc, finished_utc: utcStamp(),
        sim_seconds: (getprop("/sim/time/elapsed-sec") or 0) - st.t0,
        outcome: st.outcome, score: tot.score, grade: tot.grade, graded_count: tot.graded,
        phases: [], criteria: [], metrics: st.metrics, notes: st.notes, coaching: st.cueLog,
        fdlas: {used: jb(fdlasUsed)}};
    foreach (var p; st.phaseLog) append(res.phases, {phase: p[0], t: p[1]});
    foreach (var r; results) {
        r.graded = jb(r.graded);
        r.pass = r.kind == "report" ? nil : jb(r.pass);
        append(res.criteria, r);
    }
    if (st.outcome != "complete" and st.outcome != "touch-and-go") res.grade = "incomplete";
    lastResult = res;
    writeResult(res);
    var n = lessonsN.getNode("last-result", 1);
    n.setValue("lesson", d.id);
    n.setValue("outcome", st.outcome);
    n.setValue("grade", res.grade);
    n.setValue("score", tot.score == nil ? -1 : tot.score);
    n.setValue("file", res.file or "");
    var msg = sprintf("%s: %s, score %s", d.title, res.grade == "meets-standard" ? "meets the standard" :
                      (res.grade == "not-yet" ? "not yet" : res.grade), tot.score == nil ? "--" : sprintf("%.0f", tot.score));
    logprint(LOG_ALERT, "mga-lessons: ", msg, " (", res.file or "not saved", ")");
    if (setting("popups", 1)) gui.popupTip(msg, 6);
    if (setting("show-debrief", 1) and contains(globals, "mgaLessons")) mgaLessons.show();
};

var writeResult = func(res) {
    var dir = exportDir();
    var err = [];
    call(func {
        os.path.new(dir ~ "/x").create_dir();
        var r = [getprop("/sim/time/real/year"), getprop("/sim/time/real/month"), getprop("/sim/time/real/day"),
                 getprop("/sim/time/real/hour"), getprop("/sim/time/real/minute"), getprop("/sim/time/real/second")];
        var stamp = sprintf("%04d%02d%02d-%02d%02d%02d", r[0] or 0, r[1] or 0, r[2] or 0, r[3] or 0, r[4] or 0, r[5] or 0);
        var path = dir ~ "/" ~ stamp ~ "-" ~ res.lesson.id ~ ".json";
        res.file = path;
        var fh = io.open(path, "w");
        io.write(fh, json(res) ~ "\n");
        io.close(fh);
        # history: the lines career mode reads
        var line = {schema: SCHEMA, file: path, lesson: res.lesson.id, title: res.lesson.title,
                    started_utc: res.started_utc, pilot: res.pilot, aircraft: res.aircraft.id,
                    airport: res.airport == nil ? nil : res.airport.icao, outcome: res.outcome,
                    score: res.score, grade: res.grade, passed: [], missed: []};
        foreach (var c; res.criteria) {
            if (c.kind == "report" or c.graded.__json != "true") continue;
            append(c.pass.__json == "true" ? line.passed : line.missed, c.id);
        }
        var hf = io.open(dir ~ "/history.jsonl", "a");
        io.write(hf, json(line) ~ "\n");
        io.close(hf);
    }, [], nil, nil, err);
    if (size(err)) {
        res.file = nil;
        logprint(LOG_ALERT, "mga-lessons: could not write the result: ", err[0]);
    }
};

var timer = maketimer(0.1, func {
    var err = [];
    call(tick, [], nil, nil, err);
    if (size(err)) {
        logprint(LOG_ALERT, "mga-lessons: stopped: ", err[0], " at ", err[1] or "?", ":", err[2] or "?");
        if (st != nil) { st.outcome = "error"; timer.stop(); st = nil; lessonsN.setValue("active", ""); }
    }
});
