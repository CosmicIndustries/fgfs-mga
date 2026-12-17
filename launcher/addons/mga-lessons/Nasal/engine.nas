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
var ENGINE = "mga-lessons 0.1.0";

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
             pattern: {direction: "left", tpa: 1000, aim: 1000, glidepath: 3.0},
             hold: {duration: 600, alt: 0, hdg: 0, ias: 0}};
    foreach (var m; n.getChildren("aircraft-match")) append(d.match, m.getValue());
    var p = n.getNode("pattern");
    if (p != nil) {
        d.pattern.direction = p.getValue("direction") or "left";
        d.pattern.tpa = p.getValue("tpa-agl-ft") or 1000;
        d.pattern.aim = p.getValue("aim-point-ft");
        if (d.pattern.aim == nil) d.pattern.aim = 1000;
        d.pattern.glidepath = p.getValue("glidepath-deg") or 3.0;
    }
    var h = n.getNode("hold");
    if (h != nil) {
        d.hold.duration = h.getValue("duration-s") or 600;
        d.hold.alt = h.getValue("altitude-ft") or 0;
        d.hold.hdg = h.getValue("heading-deg") or 0;
        d.hold.ias = h.getValue("airspeed-kt") or 0;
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
    var az = getprop("/accelerations/pilot/z-accel-fps_sec");
    return {t: t, ias: ias, gs: gsKt, hdg: hdg, hdgMag: getprop("/orientation/heading-magnetic-deg") or hdg,
            track: gsKt > 2 ? math.atan2(ve, vn) * R2D : hdg,
            altFt: getprop("/position/altitude-ft") or 0, agl: getprop("/position/altitude-agl-ft") or 0,
            vsFpm: (getprop("/velocities/vertical-speed-fps") or 0) * 60,
            roll: getprop("/orientation/roll-deg") or 0, pitch: getprop("/orientation/pitch-deg") or 0,
            nose: g(noseIdx), mains: g(mainA) or g(mainB), nz: az == nil ? nil : -az / 32.174,
            pos: geo.aircraft_position()};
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
    else patternTick(s, dt);
    if (st == nil) return;                 # the lesson finished in this tick
    st.lastS = s;
    if (st != nil and s.t - st.t0 > setting("max-minutes", 45) * 60) stop("timed out");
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
            phaseTo("takeoff", sprintf("Runway %s: climb at Vy, pattern altitude %d ft MSL (%d AGL), %s traffic",
                    rw.id, math.round(st.tpaFt / 10) * 10, d.pattern.tpa, d.pattern.direction));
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
        coachBand("Climb", s.ias, critTarget("climb", "ias-kt", 79), "kt");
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
        if (math.abs(r) < 30) { phaseTo("final", "Final: 70 KIAS, aim for the 1,000-ft markers"); st.lowest = above; }
    } elsif (st.phase == "final") {
        if (st.lowest == nil or above < st.lowest) st.lowest = above;
        if (above <= 500 and above >= 50) {
            addSample("final:ias-kt", s.ias, dt);
            # angle above the aim point, against a 3-degree visual path (KEZM's PAPIs are 3.00 deg)
            var dist = st.aimM - x;
            var pathDev = dist > 30 ? math.atan2(above / M2FT, dist) * R2D - d.pattern.glidepath : nil;
            if (pathDev != nil) addSample("final:path-dev-deg", pathDev, dt);
            lessonsN.setValue("live/path-dev-deg", pathDev == nil ? 0 : pathDev);
            var fc = critBand("final", "ias-kt");
            var sc = bandCue("Final", s.ias, critTarget("final", "ias-kt", 70), fc == nil ? -5 : fc.low, fc == nil ? 10 : fc.high, "kt", nil);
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
        if (s.nose and !s.mains and !contains(st.metrics, "nose-wheel-first")) setMetric("nose-wheel-first", 1);
        if (s.mains) {
            if (!contains(st.metrics, "nose-wheel-first")) setMetric("nose-wheel-first", 0);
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
    say(sprintf("Touchdown %d ft %s the aim point", math.abs(past), past >= 0 ? "past" : "short of"), 3);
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

# --------------------------------------------------------------- grading and the result file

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
            if (c.kind == "event") { var e = evalEvent(v, c.min, c.max); r.pass = e.pass; r.score = e.score; }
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
        airport: rw == nil ? nil : {icao: rw.icao, runway: rw.id, field_elevation_ft: rw.fieldFt,
                                    pattern_altitude_msl_ft: st.tpaFt, direction: d.pattern.direction},
        target: d.type == "hold" ? {altitude_ft: st.target.alt, heading_deg: st.target.hdg, airspeed_kt: st.target.ias} : nil,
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
