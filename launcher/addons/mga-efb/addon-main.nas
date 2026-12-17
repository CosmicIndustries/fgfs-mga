# mga-efb: an electronic flight bag in the sim (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
#
# A tablet window (Ctrl-E, or the Flight bag menu) with the pages a pilot keeps on an iPad: nearest airports,
# airport details (runways, frequencies), the nav log of the route loaded in FlightGear's route manager,
# the weather the sim is flying in, fuel and weight, and a flight timer. Everything is read from FlightGear's
# own navigation data and properties; nothing is downloaded and nothing is invented. Where a value is missing
# the page says so. It only reads; it never changes the flight plan or the aircraft.
# Inspired by what Sky4Sim and similar MSFS tablets offer; no code or artwork from them (they are MSFS-only).

var W = 640; var H = 500;
var FONT = "LiberationFonts/LiberationSans-Regular.ttf";
var FONT_B = "LiberationFonts/LiberationSans-Bold.ttf";
var MONO = "LiberationFonts/LiberationMono-Regular.ttf";
var WHITE = [0.93, 0.93, 0.93]; var GREY = [0.62, 0.64, 0.68]; var CYAN = [0.4, 0.82, 1.0];
var GREEN = [0.4, 0.9, 0.45]; var AMBER = [1.0, 0.75, 0.25];
var PAGES = ["NEAREST", "AIRPORT", "NAV LOG", "WEATHER", "AIRCRAFT", "TIMER"];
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

var DRAW = [pageNearest, pageAirport, pageNavLog, pageWeather, pageAircraft, pageTimer];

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
    if (timer == nil) timer = maketimer(1.0, func { if (page != 1) show(page); });
    timer.start();
};
var close = func { if (win != nil) win.del(); };
var toggle = func { if (win == nil) open(); else close(); };
var next = func(d) { show(math.mod(page + d + size(PAGES), size(PAGES))); };

var main = func(addon) {
    var wheels = maketimer(1.0, watchWheels);
    setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) wheels.start(); }, 1, 0);
    globals["mgaEfb"] = {toggle: toggle, open: open, close: close, show: show, next: next};
    # Writing /sim/mga-efb/toggle from outside (instructor panel, httpd) works like Ctrl-E.
    setlistener(stateN.getNode("toggle", 1), func toggle(), 0, 1);
    note("ready (Ctrl-E)");
};
