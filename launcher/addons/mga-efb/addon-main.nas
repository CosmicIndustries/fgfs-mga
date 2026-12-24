# mga-efb: an electronic flight bag in the sim (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
#
# A tablet window (Ctrl-E, or the Flight bag menu) with the pages a pilot keeps on an iPad: nearest airports,
# airport details (runways, frequencies), the nav log of the route loaded in FlightGear's route manager,
# the weather the sim is flying in, fuel and weight, and a flight timer. Everything is read from FlightGear's
# own navigation data and properties; nothing is downloaded and nothing is invented. Where a value is missing
# the page says so. It only reads; it never changes the flight plan or the aircraft.
# Inspired by what Sky4Sim and similar MSFS tablets offer; no code or artwork from them (they are MSFS-only).
# E6B page (2026-12-23): the flight calculator (Nasal/e6b.nas): wind triangle, time and fuel with the VFR
# reserve, density altitude and true airspeed, and this aircraft's book numbers and weight against its maximum
# (data/fleet-specs.xml, from launcher/fleet-specs). Its inputs start from the sim and can be stepped by hand.

var W = 640; var H = 500;
var FONT = "LiberationFonts/LiberationSans-Regular.ttf";
var FONT_B = "LiberationFonts/LiberationSans-Bold.ttf";
var MONO = "LiberationFonts/LiberationMono-Regular.ttf";
var WHITE = [0.93, 0.93, 0.93]; var GREY = [0.62, 0.64, 0.68]; var CYAN = [0.4, 0.82, 1.0];
var GREEN = [0.4, 0.9, 0.45]; var AMBER = [1.0, 0.75, 0.25];
var PAGES = ["NEAREST", "AIRPORT", "NAV LOG", "WEATHER", "AIRCRAFT", "TIMER", "E6B"];
var M2FT = 3.28084; var NM = 1852.0;

var stateN = props.globals.getNode("/sim/mga-efb", 1);
var win = nil; var cv = nil; var body = nil; var tabs = []; var timer = nil;
var page = 0; var aptId = nil; var nearest = []; var nearestT = -100;
var timerState = {running: 0, start: 0, offT: nil, onT: nil, wasAir: 0};

var note = func(t) { logprint(LOG_INFO, "mga-efb: ", t); };
var fmtOr = func(fmt, v, none="--") { return (v == nil) ? none : sprintf(fmt, v); };

var text = func(g, x, y, size, str, c=nil, align="left-baseline", font=nil) {
    if (c == nil) c = WHITE;
    return g.createChild("text").setFont(font == nil ? FONT : font).setFontSize(size, 1).setAlignment(align)
        .setColor(c[0], c[1], c[2]).setTranslation(x, y).setText(str);
};
var line = func(g, y) { g.createChild("path").moveTo(16, y).lineTo(W - 16, y).setColor(0.3, 0.32, 0.36).setStrokeLineWidth(1); };

# ---------------------------------------------------------------- pages
# Nasal closures share their function's variables: a callback made in a loop saw only the loop's last value,
# so every NEAREST row opened the farthest airport and every tab opened TIMER (fixed 2026-12-17).
var aptCb = func(id) { return func { aptId = id; show(1); }; };
var tabCb = func(i) { return func show(i); };
var pageNearest = func(g) {
    var now = getprop("/sim/time/elapsed-sec") or 0;
    if (now - nearestT > 10 or !size(nearest)) {
        nearestT = now;
        nearest = [];
        var list = call(findAirportsWithinRange, [50], nil, nil, var err = []);
        if (list != nil) {
            foreach (var a; list) {
                if (a.id == nil) continue;
                var cd = courseAndDistance(a);
                append(nearest, {apt: a, brg: cd[0], dist: cd[1]});
            }
            nearest = sort(nearest, func(x, y) { return x.dist - y.dist; });
        }
    }
    text(g, 16, 92, 13, "Airports within 50 NM, nearest first. Tap one for its details.", GREY);
    text(g, 16, 118, 13, "ID", GREY); text(g, 90, 118, 13, "NAME", GREY);
    text(g, 470, 118, 13, "BRG", GREY, "right-baseline"); text(g, 560, 118, 13, "DIST NM", GREY, "right-baseline");
    text(g, 620, 118, 13, "ELEV", GREY, "right-baseline");
    var y = 144;
    for (var i = 0; i < size(nearest) and i < 12; i += 1) {
        var n = nearest[i];
        var a = n.apt;
        var t = text(g, 16, y, 16, a.id, CYAN, "left-baseline", FONT_B);
        text(g, 90, y, 14, substr(a.name, 0, 38));
        text(g, 470, y, 15, sprintf("%03d", math.mod(n.brg + 360, 360)), WHITE, "right-baseline", MONO);
        text(g, 560, y, 15, sprintf("%.1f", n.dist), WHITE, "right-baseline", MONO);
        text(g, 620, y, 15, sprintf("%d", a.elevation * M2FT), WHITE, "right-baseline", MONO);
        var id = a.id;
        t.addEventListener("click", aptCb(id));
        y += 26;
    }
    if (!size(nearest)) text(g, 16, 150, 15, "No airports within 50 NM in FlightGear's data.", AMBER);
};

var pageAirport = func(g) {
    var id = aptId;
    if (id == nil) {
        var dep = getprop("/autopilot/route-manager/departure/airport");
        id = (dep != nil and dep != "") ? dep : (size(nearest) ? nearest[0].apt.id : getprop("/sim/airport/closest-airport-id"));
    }
    var a = (id == nil or id == "") ? nil : airportinfo(id);
    if (a == nil) { text(g, 16, 110, 15, "No airport chosen. Tap one on NEAREST.", AMBER); return; }
    text(g, 16, 104, 24, a.id, CYAN, "left-baseline", FONT_B);
    text(g, 110, 104, 17, a.name);
    var cd = courseAndDistance(a);
    text(g, 16, 130, 14, sprintf("Elevation %d ft    From you: %03d deg, %.1f NM", a.elevation * M2FT,
                                 math.mod(cd[0] + 360, 360), cd[1]), GREY);
    line(g, 142);
    text(g, 16, 164, 13, "RUNWAY", GREY); text(g, 150, 164, 13, "LENGTH FT", GREY);
    text(g, 270, 164, 13, "WIDTH FT", GREY); text(g, 380, 164, 13, "HEADING", GREY);
    var y = 188;
    var ids = sort(keys(a.runways), cmp);
    foreach (var rid; ids) {
        var r = a.runways[rid];
        text(g, 16, y, 15, rid, WHITE, "left-baseline", FONT_B);
        text(g, 150, y, 15, sprintf("%d", r.length * M2FT), WHITE, "left-baseline", MONO);
        text(g, 270, y, 15, sprintf("%d", r.width * M2FT), WHITE, "left-baseline", MONO);
        text(g, 380, y, 15, sprintf("%03d true", r.heading), WHITE, "left-baseline", MONO);
        y += 22;
        if (y > 330) break;
    }
    line(g, y - 8);
    text(g, 16, y + 14, 13, "FREQUENCIES", GREY);
    y += 38;
    var comms = a.comms();
    if (!size(comms)) text(g, 16, y, 14, "None in FlightGear's data for this airport.", AMBER);
    var col = 0;
    foreach (var c; comms) {
        text(g, 16 + col * 210, y, 14, sprintf("%-6s %.3f", c.ident, c.frequency), WHITE, "left-baseline", MONO);
        col += 1;
        if (col == 3) { col = 0; y += 22; }
        if (y > H - 20) break;
    }
};

var pageNavLog = func(g) {
    var fp = call(flightplan, [], nil, nil, var err = []);
    if (fp == nil or fp.getPlanSize() < 2) {
        text(g, 16, 110, 15, "No route loaded. Load or build one in FlightGear's Route Manager (Autopilot menu)", AMBER);
        text(g, 16, 132, 15, "and it shows here as a nav log.", AMBER);
        return;
    }
    var gs = getprop("/velocities/groundspeed-kt") or 0;
    var ff = 0;
    foreach (var e; props.globals.getNode("/engines", 1).getChildren("engine")) ff += (e.getValue("fuel-flow-gph") or 0);
    text(g, 16, 92, 13, sprintf("Times use your ground speed now (%d kt); fuel uses your fuel flow now (%.1f gph).", gs, ff), GREY);
    text(g, 16, 118, 13, "WAYPOINT", GREY); text(g, 200, 118, 13, "CRS", GREY, "right-baseline");
    text(g, 290, 118, 13, "LEG NM", GREY, "right-baseline"); text(g, 380, 118, 13, "TOTAL NM", GREY, "right-baseline");
    text(g, 470, 118, 13, "ETE", GREY, "right-baseline"); text(g, 560, 118, 13, "FUEL GAL", GREY, "right-baseline");
    var cur = fp.current;
    var total = 0; var y = 144;
    for (var i = 0; i < fp.getPlanSize() and y < H - 14; i += 1) {
        var wp = fp.getWP(i);
        var leg = (i == 0) ? 0 : (wp.leg_distance or 0);
        total += leg;
        var c = (i == cur) ? GREEN : (i < cur ? GREY : WHITE);
        text(g, 16, y, 15, wp.wp_name, c, "left-baseline", FONT_B);
        text(g, 200, y, 15, i == 0 ? "" : sprintf("%03d", wp.leg_bearing or 0), c, "right-baseline", MONO);
        text(g, 290, y, 15, sprintf("%.1f", leg), c, "right-baseline", MONO);
        text(g, 380, y, 15, sprintf("%.1f", total), c, "right-baseline", MONO);
        var ete = (gs > 30) ? total / gs * 60 : nil;
        text(g, 470, y, 15, ete == nil ? "--" : sprintf("%d:%02d", ete / 60, math.mod(ete, 60)), c, "right-baseline", MONO);
        text(g, 560, y, 15, (ete == nil or ff <= 0) ? "--" : sprintf("%.1f", ff * ete / 60), c, "right-baseline", MONO);
        y += 22;
    }
};

var pageWeather = func(g) {
    var real = getprop("/environment/realwx/enabled") or getprop("/environment/params/real-world-weather-fetch");
    var metar = getprop("/environment/metar/data") or "";
    text(g, 16, 92, 13, real ? "Live weather fetch is on: the report below is what FlightGear downloaded."
                             : "Live weather is off: this is the weather the sim is set to, not a real report.", GREY);
    text(g, 16, 124, 14, "REPORT", GREY);
    var y = 148;
    if (metar == "") { text(g, 16, y, 15, "No METAR in the sim.", AMBER); y += 24; }
    else {
        while (size(metar) and y < 230) { text(g, 16, y, 15, substr(metar, 0, 64), WHITE, "left-baseline", MONO); metar = substr(metar, 64); y += 22; }
    }
    line(g, y);
    y += 26;
    text(g, 16, y, 14, "WHERE YOU ARE NOW", GREY); y += 26;
    var rows = [
        ["Wind", sprintf("%03d at %d kt", getprop("/environment/wind-from-heading-deg") or 0, getprop("/environment/wind-speed-kt") or 0)],
        ["Outside air", fmtOr("%.0f C", getprop("/environment/temperature-degc"))],
        ["Altimeter (QNH)", fmtOr("%.2f inHg", getprop("/environment/pressure-sea-level-inhg"))],
        ["Visibility", fmtOr("%.1f SM", (getprop("/environment/visibility-m") or 0) / 1609.34)],
        ["Density altitude", fmtOr("%d ft", getprop("/environment/density-altitude-ft"))],
    ];
    foreach (var r; rows) { text(g, 16, y, 15, r[0], GREY); text(g, 260, y, 15, r[1], WHITE, "left-baseline", MONO); y += 24; }
};

var pageAircraft = func(g) {
    text(g, 16, 92, 13, (getprop("/sim/description") or getprop("/sim/aircraft") or "?"), GREY);
    var y = 124;
    text(g, 16, y, 14, "FUEL", GREY); y += 24;
    var totalGal = 0;
    foreach (var t; props.globals.getNode("/consumables/fuel", 1).getChildren("tank")) {
        var cap = t.getValue("capacity-gal_us") or 0;
        if (cap < 1) continue;   # fuel lines and empty placeholder tanks
        var lvl = t.getValue("level-gal_us") or 0;
        totalGal += lvl;
        var nm = t.getValue("name") or ("Tank " ~ t.getIndex());
        text(g, 16, y, 15, nm, WHITE);
        text(g, 330, y, 15, sprintf("%5.1f of %5.1f gal", lvl, cap), WHITE, "left-baseline", MONO);
        y += 22;
        if (y > 260) break;
    }
    text(g, 16, y, 15, "Total", GREY); text(g, 330, y, 15, sprintf("%5.1f gal", totalGal), WHITE, "left-baseline", MONO);
    y += 34; line(g, y - 16);
    text(g, 16, y, 14, "WEIGHT AND BALANCE (from the flight model)", GREY); y += 26;
    var wt = getprop("/fdm/jsbsim/inertia/weight-lbs") or getprop("/yasim/gross-weight-lbs");
    var cg = getprop("/fdm/jsbsim/inertia/cg-x-in");
    text(g, 16, y, 15, "Gross weight", GREY); text(g, 330, y, 15, fmtOr("%d lb", wt), WHITE, "left-baseline", MONO); y += 24;
    text(g, 16, y, 15, "CG (flight-model station)", GREY); text(g, 330, y, 15, fmtOr("%.1f in", cg, "not given by this flight model"), WHITE, "left-baseline", MONO); y += 24;
    text(g, 16, y + 8, 12, "Check limits against the POH: the flight model's station numbers may not match the book's datum.", AMBER);
};

var pageTimer = func(g) {
    var now = getprop("/sim/time/elapsed-sec") or 0;
    var el = timerState.running ? now - timerState.start : 0;
    text(g, W / 2, 170, 56, sprintf("%d:%02d:%02d", el / 3600, math.mod(el / 60, 60), math.mod(el, 60)), WHITE, "center-baseline", MONO);
    var b = text(g, W / 2, 230, 20, timerState.running ? "STOP" : "START", CYAN, "center-baseline", FONT_B);
    b.addEventListener("click", func {
        if (timerState.running) timerState.running = 0;
        else { timerState.running = 1; timerState.start = getprop("/sim/time/elapsed-sec") or 0; }
        show(page);
    });
    var f = func(t) { return t == nil ? "--" : sprintf("%d:%02d sim time", t / 60, math.mod(t, 60)); };
    text(g, 16, 300, 15, "Lifted off", GREY); text(g, 220, 300, 15, f(timerState.offT), WHITE, "left-baseline", MONO);
    text(g, 16, 326, 15, "Landed", GREY); text(g, 220, 326, 15, f(timerState.onT), WHITE, "left-baseline", MONO);
    if (timerState.offT != nil) {
        var air = (timerState.onT != nil and timerState.onT > timerState.offT ? timerState.onT : now) - timerState.offT;
        text(g, 16, 352, 15, "Air time", GREY); text(g, 220, 352, 15, sprintf("%.1f h", air / 3600), WHITE, "left-baseline", MONO);
    }
};

# ---------------------------------------------------------------- E6B flight calculator

var E6 = nil;          # the calculator's namespace (Nasal/e6b.nas), set in main
var fleet = nil;       # this aircraft's entry in data/fleet-specs.xml, or nil
var calc = {sub: 0, v: nil, reserve: 30, src: nil};

var vtrue = func {
    var t = getprop("/instrumentation/airspeed-indicator/true-speed-kt");
    if (t == nil) t = getprop("/fdm/jsbsim/velocities/vtrue-kts");
    return t;
};
# The runway the flight started on, from the launch settings: {hdg (true), name} or nil.
var startRunway = func {
    var apt = getprop("/sim/presets/airport-id"); var rw = getprop("/sim/presets/runway");
    if (apt == nil or apt == "" or rw == nil or rw == "") return nil;
    var info = call(airportinfo, [apt], nil, nil, var err = []);
    if (info == nil or !contains(info.runways, rw)) return nil;
    return {hdg: info.runways[rw].heading, name: rw};
};
# The flight plan's current leg, or its first leg before takeoff: course in degrees true, or nil.
var planCourse = func {
    var fp = call(flightplan, [], nil, nil, var err = []);
    if (fp == nil or fp.getPlanSize() < 2) return nil;
    var i = fp.current;
    if (i == nil or i < 1) i = 1;
    if (i >= fp.getPlanSize()) return nil;
    var wp = fp.getWP(i);
    return (wp == nil) ? nil : wp.leg_bearing;
};
# Every input from the sim as it is now. Before takeoff the plane isn't moving, so its airspeed and fuel flow
# are 0 and its "track" is noise: E6.chooseInputs puts the book cruise numbers and the flight plan or runway
# course there instead, and calc.src says where each value came from.
var calcFromSim = func {
    var vn = getprop("/velocities/speed-north-fps") or 0; var ve = getprop("/velocities/speed-east-fps") or 0;
    var gs = math.sqrt(vn * vn + ve * ve) * 0.592484;
    var trk = math.mod(math.atan2(ve, vn) * 180 / math.pi + 360, 360);
    var ff = 0;
    foreach (var e; props.globals.getNode("/engines", 1).getChildren("engine")) ff += (e.getValue("fuel-flow-gph") or 0);
    var pa = getprop("/instrumentation/altimeter/pressure-alt-ft");
    if (pa == nil) {
        var ind = getprop("/instrumentation/altimeter/indicated-altitude-ft");
        var set = getprop("/instrumentation/altimeter/setting-inhg");
        pa = (ind != nil and set != nil) ? E6.pressureAltitude(ind, set) : (getprop("/position/altitude-ft") or 0);
    }
    var cas = getprop("/instrumentation/airspeed-indicator/indicated-speed-kt") or 0;
    var oat = getprop("/environment/temperature-degc"); if (oat == nil) oat = 15;
    var tas = vtrue();
    if (tas == nil) tas = E6.tasFromCas(cas, E6.densityAltitude(pa, oat).sigma) or 0;
    var air = 1;
    foreach (var gr; props.globals.getNode("/gear", 1).getChildren("gear"))
        if (gr.getValue("wow")) air = 0;
    var book = nil;
    if (fleet != nil and fleet.getValue("cruise-ktas") != nil)
        book = {ktas: fleet.getValue("cruise-ktas"), gph: fleet.getValue("cruise-gph"), power: fleet.getValue("cruise-power") or ""};
    var rw = startRunway();
    var hdg = getprop("/orientation/heading-deg") or 0;
    var pick = E6.chooseInputs({airborne: air, tas: tas, gs: gs, track: trk, ffSim: ff, fpCourse: planCourse(),
                                rwyHdg: rw == nil ? nil : rw.hdg, rwyName: rw == nil ? nil : rw.name, acHdg: hdg, book: book});
    var dist = getprop("/autopilot/route-manager/distance-remaining-nm") or 0;
    calc.v = {crs: math.round(pick.crs), tas: math.round(pick.tas), wdir: math.round(getprop("/environment/wind-from-heading-deg") or 0),
              wspd: math.round(getprop("/environment/wind-speed-kt") or 0), dist: dist > 0.5 ? math.round(dist * 10) / 10 : 50,
              ff: math.round(pick.ff * 10) / 10, pa: math.round(pa / 10) * 10, oat: math.round(oat), cas: math.round(cas),
              rwy: math.round(rw != nil ? rw.hdg : hdg)};
    calc.src = pick.src;
    calc.src.dist = dist > 0.5 ? "flight plan" : "50 NM default, no plan";
};
var CALC_FIELDS = [
    # sub-page 0: wind and fuel
    [["crs", "True course", "%03d deg", 1, 10, 360], ["tas", "True airspeed", "%d kt", 1, 10, nil],
     ["wdir", "Wind from (true)", "%03d deg", 10, 30, 360], ["wspd", "Wind speed", "%d kt", 1, 5, nil],
     ["dist", "Distance", "%.1f NM", 1, 10, nil], ["ff", "Fuel flow", "%.1f gph", 0.1, 1, nil]],
    # sub-page 1: density altitude, TAS, runway wind
    [["pa", "Pressure altitude", "%d ft", 100, 1000, nil], ["oat", "Outside air temp", "%d C", 1, 5, nil],
     ["cas", "Calibrated airspeed", "%d kt", 1, 10, nil], ["rwy", "Runway heading (true)", "%03d deg", 10, 30, 360]],
];
var stepCb = func(key, d, wrap) {
    return func {
        var v = calc.v[key] + d;
        if (wrap != nil) v = math.mod(v + wrap, wrap);
        elsif (v < 0) v = 0;
        calc.v[key] = math.round(v * 10) / 10;
        if (calc.src != nil) calc.src[key] = "set by hand";
        show(page);
    };
};
var subCb = func(i) { return func { calc.sub = i; show(page); }; };
var calcButton = func(g, x, y, label, f) {
    var t = text(g, x, y, 15, label, CYAN, "center-baseline", FONT_B);
    t.addEventListener("click", f);
    return t;
};
var row = func(g, y, label, value, c=nil) {
    text(g, 330, y, 14, label, GREY);
    text(g, 626, y, 15, value, c == nil ? WHITE : c, "right-baseline", MONO);
};
var pageCalc = func(g) {
    if (E6 == nil) { text(g, 16, 110, 15, "The calculator didn't load (Nasal/e6b.nas).", AMBER); return; }
    if (calc.v == nil) calcFromSim();
    var subs = ["WIND + FUEL", "DENSITY ALT + RUNWAY", "THIS AIRCRAFT"];
    var x = 16;
    forindex (var i; subs) {
        var t = text(g, x, 84, 13, subs[i], i == calc.sub ? CYAN : GREY, "left-baseline", FONT_B);
        t.addEventListener("click", subCb(i));
        x += size(subs[i]) * 8 + 26;
    }
    var b = text(g, W - 16, 84, 13, "FROM SIM", GREEN, "right-baseline", FONT_B);
    b.addEventListener("click", func { calcFromSim(); show(page); });
    line(g, 94);
    if (calc.sub == 2) { calcAircraft(g); return; }
    var v = calc.v;
    var y = 120;
    foreach (var f; CALC_FIELDS[calc.sub]) {
        text(g, 16, y, 13, f[1], GREY);
        text(g, 196, y + 1, 16, sprintf(f[2], v[f[0]]), WHITE, "center-baseline", MONO);
        calcButton(g, 104, y + 22, "-" ~ f[4], stepCb(f[0], -f[4], f[5]));
        calcButton(g, 148, y + 22, "-" ~ f[3], stepCb(f[0], -f[3], f[5]));
        calcButton(g, 244, y + 22, "+" ~ f[3], stepCb(f[0], f[3], f[5]));
        calcButton(g, 288, y + 22, "+" ~ f[4], stepCb(f[0], f[4], f[5]));
        y += 52;
    }
    var vr = getprop("/environment/magnetic-variation-deg") or 0;
    if (calc.sub == 0) {
        var w = E6.windTriangle(v.crs, v.tas, v.wdir, v.wspd);
        var y2 = 120;
        if (v.tas <= 0) { text(g, 330, y2, 14, "Set a true airspeed: this plane has no", AMBER); text(g, 330, y2 + 20, 14, "book cruise speed and isn't flying.", AMBER); }
        elsif (w == nil) { text(g, 330, y2, 14, "The crosswind is stronger than", AMBER); text(g, 330, y2 + 20, 14, "your airspeed: no heading holds it.", AMBER); }
        else {
            row(g, y2, "Wind correction", sprintf("%+.0f deg %s", w.wca, w.wca >= 0 ? "R" : "L")); y2 += 24;
            row(g, y2, "Heading true / mag", sprintf("%03d / %03d", math.round(w.th), math.round(math.mod(w.th - vr + 360, 360)))); y2 += 24;
            row(g, y2, "Groundspeed", sprintf("%d kt", math.round(w.gs)), GREEN); y2 += 24;
            row(g, y2, w.head >= 0 ? "Headwind" : "Tailwind", sprintf("%d kt", math.round(math.abs(w.head)))); y2 += 24;
            row(g, y2, "Crosswind", sprintf("%d kt from the %s", math.round(math.abs(w.cross)), w.cross >= 0 ? "right" : "left")); y2 += 34;
            var tf = E6.timeFuel(v.dist, w.gs, v.ff, calc.reserve);
            if (tf != nil) {
                row(g, y2, "Time en route", E6.hmm(tf.hours), GREEN); y2 += 24;
                row(g, y2, "Fuel en route", sprintf("%.1f gal", tf.fuel)); y2 += 24;
                var rs = text(g, 330, y2, 14, sprintf("Reserve %d min (%s)", calc.reserve, calc.reserve == 30 ? "VFR day" : "VFR night"), CYAN);
                rs.addEventListener("click", func { calc.reserve = calc.reserve == 30 ? 45 : 30; show(page); });
                text(g, 626, y2, 15, sprintf("%.1f gal", tf.reserve), WHITE, "right-baseline", MONO); y2 += 24;
                var onb = 0;
                foreach (var t; props.globals.getNode("/consumables/fuel", 1).getChildren("tank")) onb += (t.getValue("level-gal_us") or 0);
                row(g, y2, "Needed / on board", sprintf("%.1f / %.1f gal", tf.total, onb), tf.total > onb ? AMBER : GREEN); y2 += 24;
            }
        }
        if (calc.src != nil)
            text(g, 16, H - 30, 11, sprintf("TAS: %s; fuel: %s; course: %s; distance: %s; wind: sim now",
                 calc.src.tas or "?", calc.src.ff or "?", calc.src.crs or "?", calc.src.dist or "?"), GREY);
        text(g, 16, H - 14, 11, "Reserve: 14 CFR 91.151 (30 min day, 45 min night; tap to switch). Magnetic uses the sim's variation here.", GREY);
    } else {
        var da = E6.densityAltitude(v.pa, v.oat);
        var y2 = 120;
        row(g, y2, "Density altitude", sprintf("%d ft", math.round(da.da / 10) * 10), GREEN); y2 += 24;
        row(g, y2, "Off standard (ISA)", sprintf("%+.0f C", da.isaDevC)); y2 += 24;
        row(g, y2, "True airspeed", sprintf("%d kt", math.round(E6.tasFromCas(v.cas, da.sigma)))); y2 += 24;
        row(g, y2, "Air density / standard", sprintf("%.0f%%", da.sigma * 100)); y2 += 34;
        var c = E6.windComponents(v.rwy, getprop("/environment/wind-from-heading-deg") or 0, getprop("/environment/wind-speed-kt") or 0);
        row(g, y2, sprintf("Runway %03d: %s", v.rwy, c.head >= 0 ? "headwind" : "tailwind"), sprintf("%d kt", math.round(math.abs(c.head))), c.head < 0 ? AMBER : WHITE); y2 += 24;
        row(g, y2, "Crosswind", sprintf("%d kt from the %s", math.round(math.abs(c.cross)), c.cross >= 0 ? "right" : "left")); y2 += 24;
        text(g, 16, H - 14, 11, "ISA 1976 atmosphere; TAS without compressibility (fine below about 200 kt). Runway wind uses the wind now.", GREY);
    }
};
var calcAircraft = func(g) {
    var y = 122;
    if (fleet == nil) {
        text(g, 16, y, 15, "No book numbers for " ~ (getprop("/sim/aircraft") or "this aircraft") ~ " in the fleet table.", AMBER);
        text(g, 16, y + 22, 13, "The fleet table (launcher/fleet-specs) has the planes fgfs-mga flies.", GREY);
        return;
    }
    text(g, 16, y, 17, fleet.getValue("title") or "?", CYAN, "left-baseline", FONT_B); y += 30;
    var kn = func(name, label) {
        var v = fleet.getValue(name);
        text(g, 16, y, 14, label, GREY);
        text(g, 300, y, 15, v == nil ? "not in the table" : sprintf("%d KIAS", v), v == nil ? GREY : WHITE, "right-baseline", MONO);
        y += 22;
    };
    kn("vx-kias", "Vx best angle"); kn("vy-kias", "Vy best rate"); kn("vmc-kias", "Vmc (red line)"); kn("final-kias", "Final approach");
    y += 8;
    var mtow = fleet.getValue("mtow-lb");
    var wt = getprop("/fdm/jsbsim/inertia/weight-lbs") or getprop("/yasim/gross-weight-lbs");
    text(g, 16, y, 14, "Gross weight now (flight model)", GREY);
    text(g, 300, y, 15, wt == nil ? "--" : sprintf("%d lb", wt), WHITE, "right-baseline", MONO); y += 22;
    text(g, 16, y, 14, "Maximum weight (book)", GREY);
    text(g, 300, y, 15, mtow == nil ? "--" : sprintf("%d lb", mtow), WHITE, "right-baseline", MONO); y += 22;
    if (wt != nil and mtow != nil) {
        var m = mtow - wt;
        text(g, 16, y, 15, m >= 0 ? sprintf("%d lb under the maximum", m) : sprintf("%d lb OVER the maximum", -m), m >= 0 ? GREEN : AMBER, "left-baseline", FONT_B);
        y += 26;
    }
    var ck = fleet.getValue("cruise-ktas");
    if (ck != nil) {
        var cg = fleet.getValue("cruise-gph");
        text(g, 16, y, 14, sprintf("Cruise, %s power (book)", fleet.getValue("cruise-power") or "?"), GREY);
        text(g, 600, y, 15, cg == nil ? sprintf("%d KTAS", ck) : sprintf("%d KTAS, %.1f gph", ck, cg), WHITE, "right-baseline", MONO); y += 22;
    }
    var lim = fleet.getValue("limit-sink-fpm");
    if (lim != nil) {
        text(g, 16, y, 14, "Gear design sink rate (landing rate limit)", GREY);
        text(g, 600, y, 15, sprintf("%d ft/min", lim), WHITE, "right-baseline", MONO); y += 22;
    }
    text(g, 16, H - 30, 11, "Weights: the flight model's, not this airframe's weight sheet; balance (CG) is on the AIRCRAFT page.", GREY);
    text(g, 16, H - 14, 11, "Book numbers and their sources: launcher/fleet-specs/fleet-specs.json. Always check the real POH.", GREY);
};

# The fleet table entry whose match is the longest prefix of /sim/aircraft.
var pickFleet = func(base) {
    var n = call(io.read_properties, [base ~ "/data/fleet-specs.xml"], nil, nil, var err = []);
    if (n == nil) return nil;
    var id = string.lc(getprop("/sim/aircraft") or "");
    var best = nil; var bestLen = 0;
    foreach (var a; n.getChildren("aircraft")) {
        foreach (var m; a.getChildren("match")) {
            var lm = string.lc(m.getValue() or "");
            if (size(lm) and size(id) >= size(lm) and substr(id, 0, size(lm)) == lm and size(lm) > bestLen) { best = a; bestLen = size(lm); }
        }
    }
    return best;
};

var DRAW = [pageNearest, pageAirport, pageNavLog, pageWeather, pageAircraft, pageTimer, pageCalc];

# Lift-off and landing from the wheels, for the timer page (kept whether or not the window is open).
var watchWheels = func {
    var air = 1;
    foreach (var gr; props.globals.getNode("/gear", 1).getChildren("gear"))
        if (gr.getValue("wow")) air = 0;
    var now = getprop("/sim/time/elapsed-sec") or 0;
    if (air and !timerState.wasAir and now > 5) timerState.offT = now;
    if (!air and timerState.wasAir) timerState.onT = now;
    timerState.wasAir = air;
};

# ---------------------------------------------------------------- window
var show = func(p) {
    page = p;
    stateN.setValue("page", PAGES[page]);
    if (body == nil) return;
    forindex (var i; tabs) {
        var c = (i == page) ? CYAN : GREY;
        tabs[i].setColor(c[0], c[1], c[2]);
    }
    body.removeAllChildren();
    var err = [];
    call(DRAW[page], [body], nil, nil, err);
    if (size(err)) { text(body, 16, 120, 14, "This page hit an error: " ~ err[0], AMBER); logprint(LOG_ALERT, "mga-efb: ", err[0]); }
    stateN.setIntValue("draws", (stateN.getValue("draws") or 0) + 1);
};

var open = func {
    if (win != nil) return;
    win = canvas.Window.new([W, H], "dialog").set("title", "Flight bag (Ctrl-E hides)");
    win.del = func { if (timer != nil) timer.stop(); call(canvas.Window.del, [], me); win = nil; body = nil; tabs = []; stateN.setBoolValue("visible", 0); };
    cv = win.createCanvas().set("background", "#16181ef2");
    var top = cv.createGroup();
    tabs = [];
    var x = 16;
    forindex (var i; PAGES) {
        var t = text(top, x, 40, 15, PAGES[i], GREY, "left-baseline", FONT_B);
        t.addEventListener("click", tabCb(i));
        append(tabs, t);
        x += size(PAGES[i]) * 10 + 22;
    }
    top.createChild("path").moveTo(16, 56).lineTo(W - 16, 56).setColor(0.4, 0.82, 1).setStrokeLineWidth(1.5);
    body = cv.createGroup();
    stateN.setBoolValue("visible", 1);
    show(page);
    if (timer == nil) timer = maketimer(1.0, func { if (page != 1 and page != 6) show(page); });
    timer.start();
};
var close = func { if (win != nil) win.del(); };
var toggle = func { if (win == nil) open(); else close(); };
var next = func(d) { show(math.mod(page + d + size(PAGES), size(PAGES))); };

var main = func(addon) {
    var err = [];
    call(io.load_nasal, [addon.basePath ~ "/Nasal/e6b.nas", "mgaE6b"], nil, nil, err);
    if (size(err)) logprint(LOG_ALERT, "mga-efb: calculator not loaded: ", err[0]);
    else E6 = globals["mgaE6b"];
    setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) fleet = pickFleet(addon.basePath); }, 1, 0);
    var wheels = maketimer(1.0, watchWheels);
    setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) wheels.start(); }, 1, 0);
    globals["mgaEfb"] = {toggle: toggle, open: open, close: close, show: show, next: next,
                         calcSub: func(i) { calc.sub = i; show(6); }, calcValues: func { return calc.v; },
                         calcFromSim: func { calcFromSim(); show(6); }, calcSources: func { return calc.src; }};
    # Writing /sim/mga-efb/toggle from outside (instructor panel, httpd) works like Ctrl-E.
    setlistener(stateN.getNode("toggle", 1), func toggle(), 0, 1);
    note("ready (Ctrl-E)");
};
