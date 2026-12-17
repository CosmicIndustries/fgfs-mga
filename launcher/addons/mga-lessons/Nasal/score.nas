# mga-lessons scoring: pure functions, no property tree, so they can be unit tested outside
# FlightGear (tests/nasal-run + tests/lessons-score-test.nas). GPL-2.0-or-later.
#
# A lesson's criteria are graded in one of three ways:
#   band   a value sampled through a phase (altitude on downwind, airspeed on final). Each sample
#          is weighted by its time step; the criterion's score is the share of time inside
#          [target + low, target + high], and it passes when that share is at least pass-fraction.
#   event  one value measured once (crosswind turn altitude, touchdown distance past the aim
#          point). Pass when min <= value <= max; score 100 or 0.
#   report shown and saved, never graded (sink rate, peak g, bounces).
# The lesson score is the weighted mean of the graded criteria's scores. "meets-standard" needs
# every graded criterion to pass; one miss is "not-yet". A criterion with no data (the phase
# never happened) counts as a miss with score 0.

var SCHEMA = "mga-lesson-result/1";

var median = func(v) {
    var n = size(v);
    if (n == 0) return nil;
    var s = sort(v, func(a, b) { return a - b; });
    if (n - 2 * int(n / 2) == 1) return s[(n - 1) / 2];
    return (s[n / 2 - 1] + s[n / 2]) / 2;
};

# samples: vector of [value, dt]. target: number. low/high: offsets (low is negative or zero).
var evalBand = func(samples, target, low, high, passFraction) {
    var r = {n: size(samples), fraction: nil, score: 0, pass: 0, mean: nil, lowest: nil, highest: nil,
             target: target, min: nil, max: nil};
    if (target == nil or r.n == 0) return r;
    r.min = target + low;
    r.max = target + high;
    var tot = 0; var inside = 0; var sum = 0;
    foreach (var s; samples) {
        var v = s[0]; var dt = s[1];
        if (dt == nil or dt <= 0) dt = 0.0001;
        tot += dt;
        sum += v * dt;
        if (v >= r.min and v <= r.max) inside += dt;
        if (r.lowest == nil or v < r.lowest) r.lowest = v;
        if (r.highest == nil or v > r.highest) r.highest = v;
    }
    r.fraction = inside / tot;
    r.mean = sum / tot;
    r.score = 100 * r.fraction;
    r.pass = r.fraction >= passFraction ? 1 : 0;
    return r;
};

var evalEvent = func(value, min, max) {
    var r = {value: value, min: min, max: max, pass: 0, score: 0};
    if (value == nil) return r;
    if (isstr(value)) { r.pass = 0; return r; }
    var ok = 1;
    if (min != nil and value < min) ok = 0;
    if (max != nil and value > max) ok = 0;
    r.pass = ok;
    r.score = ok ? 100 : 0;
    return r;
};

# results: vector of hashes with graded, weight, score, pass
var total = func(results) {
    var w = 0; var s = 0; var allPass = 1; var graded = 0;
    foreach (var r; results) {
        if (!r.graded) continue;
        graded += 1;
        var wt = r.weight == nil ? 1 : r.weight;
        w += wt;
        s += wt * (r.score == nil ? 0 : r.score);
        if (!r.pass) allPass = 0;
    }
    if (graded == 0 or w <= 0) return {score: nil, grade: "not-graded", graded: 0};
    return {score: s / w, grade: allPass ? "meets-standard" : "not-yet", graded: graded};
};

# --------------------------------------------------------------- live coaching cues

# Straight-and-level cue from smoothed trends. All inputs in feet, ft/min, degrees, deg/min, kt.
# Returns nil when nothing needs saying, else {key, text}. The order is the order a CFI would fix
# things in: bank first (it causes the heading drift), then pitch/altitude, then heading, then speed.
var holdCue = func(altDev, vsFpm, hdgDev, hdgRateDpm, rollDeg, iasDev) {
    if (rollDeg != nil and math.abs(rollDeg) >= 3) {
        return {key: "bank", text: sprintf("%s wing low %.0f deg: level the wings on the horizon, then relax the stick",
                rollDeg > 0 ? "Right" : "Left", math.abs(rollDeg))};
    }
    if (altDev != nil and vsFpm != nil) {
        if (math.abs(altDev) >= 60 and altDev * vsFpm > 0 and math.abs(vsFpm) >= 50) {
            return {key: "alt-away", text: sprintf("%d ft %s and still %s %d fpm: %s, then trim the pressure out",
                    math.abs(altDev), altDev > 0 ? "high" : "low", vsFpm > 0 ? "climbing" : "descending", math.abs(vsFpm),
                    vsFpm > 0 ? "lower the nose a hair" : "raise the nose a hair")};
        }
        if (math.abs(vsFpm) >= 100 and math.abs(altDev) < 60) {
            return {key: "vs", text: sprintf("%s %d fpm: small pitch change, about one finger-width on the horizon, then trim",
                    vsFpm > 0 ? "Climbing" : "Descending", math.abs(vsFpm))};
        }
        if (math.abs(altDev) >= 100 and math.abs(vsFpm) < 50) {
            return {key: "alt-hold", text: sprintf("Level but %d ft %s: %s 100-200 fpm back to the altitude",
                    math.abs(altDev), altDev > 0 ? "high" : "low", altDev > 0 ? "descend" : "climb")};
        }
    }
    if (hdgRateDpm != nil and math.abs(hdgRateDpm) >= 6) {
        return {key: "drift", text: sprintf("Heading creeping %s %.0f deg/min with wings level: check the ball (rudder) and pick a point on the horizon",
                hdgRateDpm > 0 ? "right" : "left", math.abs(hdgRateDpm))};
    }
    if (hdgDev != nil and math.abs(hdgDev) >= 8) {
        return {key: "hdg", text: sprintf("%.0f deg %s of heading: gentle %s bank, about 5-10 deg, until it's back",
                math.abs(hdgDev), hdgDev > 0 ? "right" : "left", hdgDev > 0 ? "left" : "right")};
    }
    if (iasDev != nil and math.abs(iasDev) >= 8) {
        return {key: "ias", text: sprintf("%.0f kt %s: hold the altitude and adjust power", math.abs(iasDev), iasDev > 0 ? "fast" : "slow")};
    }
    return nil;
};

# Pattern cue for a band criterion: value vs target with its trend (per minute).
var bandCue = func(label, value, target, low, high, unit, trendPerMin) {
    if (value == nil or target == nil) return nil;
    var d = value - target;
    if (d >= low and d <= high) return nil;
    var dir = d > 0 ? (unit == "ft" ? "high" : "fast") : (unit == "ft" ? "low" : "slow");
    var fix = "";
    if (unit == "ft") fix = d > 0 ? "Lower the nose slightly and trim" : "Raise the nose slightly, add power if slow";
    else fix = d > 0 ? "Raise the nose slightly or reduce power" : "Lower the nose slightly or add power";
    var tr = "";
    if (trendPerMin != nil and math.abs(trendPerMin) >= (unit == "ft" ? 100 : 3) and trendPerMin * d > 0)
        tr = sprintf(" and still going %s", dir == "high" ? "up" : (dir == "low" ? "down" : (dir == "fast" ? "faster" : "slower")));
    return {key: label ~ "-" ~ dir, text: sprintf("%s: %.0f %s %s%s. %s", label, math.abs(d), unit, dir, tr, fix)};
};

# Visual approach path cue. devDeg: degrees above (+) or below (-) the path; distFt to the aim point.
# Quiet within 0.3 deg (about what one PAPI light's change covers); says how many feet that is here.
var pathCue = func(devDeg, distFt) {
    if (devDeg == nil or math.abs(devDeg) < 0.3) return nil;
    var ft = math.abs(devDeg) * math.pi / 180 * distFt;
    if (devDeg > 0)
        return {key: "path-high", text: sprintf("High on the 3-degree path by about %d ft: ease the power back, keep the speed with pitch", ft)};
    return {key: "path-low", text: sprintf("Low on the 3-degree path by about %d ft: add power, don't pull the nose up without it", ft)};
};

# Cross-country course cue. xtkNm: nautical miles right (+) or left (-) of the course line.
# Quiet within 1 nm (a third of the ACS's 3 nm); past it, which way to turn and by about how much
# to rejoin within a few minutes (about 10 deg per nm off, at most 30).
var courseCue = func(xtkNm) {
    if (xtkNm == nil or math.abs(xtkNm) < 1) return nil;
    var turn = math.abs(xtkNm) * 10;
    if (turn > 30) turn = 30;
    return {key: xtkNm > 0 ? "course-right" : "course-left",
            text: sprintf("%.1f nm %s of course: turn %s about %d deg to rejoin, then correct for the wind",
                          math.abs(xtkNm), xtkNm > 0 ? "right" : "left", xtkNm > 0 ? "left" : "right", turn)};
};

# ILS needles, as FlightGear's nav radio sets them: heading-needle-deflection-norm is -1..1 of full
# scale, + = needle right (fly right); gs-needle-deflection-norm is -1..1, + = needle up (you're
# below the glideslope). Quiet within a quarter scale.
var locCue = func(norm) {
    if (norm == nil or math.abs(norm) < 0.25) return nil;
    var turn = math.abs(norm) >= 0.75 ? 10 : 5;
    return {key: norm > 0 ? "loc-right" : "loc-left",
            text: sprintf("Localizer needle %s, %d%% of full scale: turn %s about %d deg, then hold the new heading",
                          norm > 0 ? "right" : "left", math.abs(norm) * 100, norm > 0 ? "right" : "left", turn)};
};

var gsCue = func(norm) {
    if (norm == nil or math.abs(norm) < 0.25) return nil;
    return norm > 0 ?
        {key: "gs-below", text: sprintf("Below the glideslope (needle up %d%%): ease the descent, about 100 fpm less", norm * 100)} :
        {key: "gs-above", text: sprintf("Above the glideslope (needle down %d%%): descend a little more, about 100 fpm", -norm * 100)};
};

# --------------------------------------------------------------- JSON

var jstr = func(s) {
    s = s ~ "";
    var out = "";
    for (var i = 0; i < size(s); i += 1) {
        var c = s[i];
        if (c == 34) out ~= "\\\"";
        elsif (c == 92) out ~= "\\\\";
        elsif (c == 10) out ~= "\\n";
        elsif (c < 32) out ~= " ";
        else out ~= chr(c);
    }
    return '"' ~ out ~ '"';
};

# Strings stay strings (isstr), so a runway called "02" is never written as 2. Hash keys are
# sorted so the output is stable. Numbers get 6 significant digits; NaN becomes null.
var join = func(sep, parts) {
    var out = "";
    forindex (var i; parts) out ~= (i ? sep : "") ~ parts[i];
    return out;
};

# A JSON true/false: Nasal has no boolean type, so wrap 0/1 with jb() where a boolean is meant.
var jb = func(b) { return {__json: b ? "true" : "false"}; };

var json = func(v) {
    if (v == nil) return "null";
    if (isvec(v)) {
        var parts = [];
        foreach (var x; v) append(parts, json(x));
        return "[" ~ join(",", parts) ~ "]";
    }
    if (ishash(v)) {
        if (contains(v, "__json")) return v.__json;
        var parts = [];
        foreach (var k; sort(keys(v), cmp)) append(parts, jstr(k) ~ ":" ~ json(v[k]));
        return "{" ~ join(",", parts) ~ "}";
    }
    if (isstr(v)) return jstr(v);
    if (isnum(v)) {
        if (v != v) return "null";
        if (v == int(v) and math.abs(v) < 1e15) return sprintf("%d", v);
        return sprintf("%.6g", v);
    }
    return "null";
};
