# mga-gtn: a touchscreen GPS nav/com that works like a GTN 650/750 (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
#
# MGA's Arrows carry a Garmin GTN 650/750 (MGA Arrow systems packet). FlightGear has no GTN, and Garmin's
# software and artwork cannot be used, so this is an independent design that does the same jobs, driven by
# FlightGear's own radios, GPS and route manager. Click the screen as you would touch the real one.
#   - Top strip: COM1 and NAV1, active and standby. Click a standby to type it; click the arrows to swap.
#   - HOME: Map, Flight plan, Direct-To, Nearest airports, and the CDI source (GPS or VLOC).
#   - MAP: heading-up moving map with airports, VORs, NDBs, fixes, the route; range - and +.
#   - FPL: the route manager's legs, active leg in magenta; click a leg to fly to it.
#   - DIRECT-TO: type an airport, VOR, NDB or fix; ACTIVATE sends the GPS direct to it.
#   - NEAREST: airports within 50 nm; click one for Direct-To.
# It opens from the GTN menu (FlightGear has no free Ctrl key left).
# Size: 750 (tall) by default, 650 (short) from the menu. Values in /sim/mga-gtn/ for tests.

var FONT = "LiberationFonts/LiberationSans-Regular.ttf";
var FONT_B = "LiberationFonts/LiberationSans-Bold.ttf";
var MONO = "LiberationFonts/LiberationMono-Bold.ttf";
var WHITE = [0.93, 0.93, 0.93]; var GREY = [0.55, 0.57, 0.6]; var CYAN = [0.3, 0.85, 1.0];
var GREEN = [0.35, 0.95, 0.4]; var MAGENTA = [1.0, 0.3, 1.0]; var AMBER = [1.0, 0.75, 0.2];
var SIZES = {"750": [600, 560], "650": [600, 270]};
var RANGES = [1, 2, 5, 10, 20, 40, 80];

var stateN = props.globals.getNode("/sim/mga-gtn", 1);
var win = nil; var cv = nil; var root = nil; var body = nil; var strip = nil; var timer = nil;
var model = "750"; var page = "HOME"; var rangeIdx = 2; var entry = ""; var entryTarget = "";
var map = nil; var nearest = []; var nearestT = -100;

# props.Node.getBoolValue() takes no path (it reads the node itself), so read the child with getValue().
var isVisible = func { return stateN.getValue("visible") ? 1 : 0; };
var note = func(t) { logprint(LOG_INFO, "mga-gtn: ", t); };

var text = func(g, x, y, size, str, c=nil, align="left-baseline", font=nil) {
    if (c == nil) c = WHITE;
    return g.createChild("text").setFont(font == nil ? FONT : font).setFontSize(size, 1).setAlignment(align)
        .setColor(c[0], c[1], c[2]).setTranslation(x, y).setText(str);
};
var button = func(g, x, y, w, h, label, cb, size=15, c=nil) {
    var b = g.createChild("group");
    b.createChild("path").rect(x, y, w, h, {"border-radius": 6})
        .setColorFill(0.16, 0.2, 0.26).setColor(0.38, 0.45, 0.55).setStrokeLineWidth(1.5);
    text(b, x + w / 2, y + h / 2, size, label, c, "center-center", FONT_B);
    b.addEventListener("click", func { call(cb, [], nil, nil, var err = []); if (size(err)) note(err[0]); });
    return b;
};

# ---------------------------------------------------------------- radios
var freqFmt = func(v, com) { return v == nil ? "---.--" : sprintf(com ? "%.3f" : "%.2f", v); };
var radio = func(kind) { return kind == "COM" ? "/instrumentation/comm[0]/frequencies/" : "/instrumentation/nav[0]/frequencies/"; };
var swap = func(kind) {
    var p = radio(kind);
    var a = getprop(p ~ "selected-mhz"); var s = getprop(p ~ "standby-mhz");
    setprop(p ~ "selected-mhz", s); setprop(p ~ "standby-mhz", a);
    drawStrip();
};
var setStandby = func(kind, str) {
    var v = num(str);
    if (v == nil) return 0;
    if (kind == "COM" and (v < 118 or v > 136.991)) return 0;
    if (kind == "NAV" and (v < 108 or v > 117.951)) return 0;
    setprop(radio(kind) ~ "standby-mhz", v);
    return 1;
};

var drawStrip = func {
    strip.removeAllChildren();
    var w = SIZES[model][0];
    strip.createChild("path").rect(0, 0, w, 52).setColorFill(0.05, 0.06, 0.08);
    var cell = func(x, kind, com) {
        var p = radio(kind);
        text(strip, x, 16, 12, kind ~ "1", GREY);
        var act = text(strip, x, 42, 22, freqFmt(getprop(p ~ "selected-mhz"), com), GREEN, "left-baseline", MONO);
        var sb = text(strip, x + 150, 42, 18, freqFmt(getprop(p ~ "standby-mhz"), com), CYAN, "left-baseline", MONO);
        var sw = strip.createChild("group");
        sw.createChild("path").rect(x + 112, 24, 32, 22, {"border-radius": 4}).setColorFill(0.16, 0.2, 0.26);
        text(sw, x + 128, 35, 14, "<->", WHITE, "center-center", FONT_B);
        sw.addEventListener("click", func swap(kind));
        sb.addEventListener("click", func { entry = ""; entryTarget = kind; show("KEYPAD"); });
    };
    cell(8, "COM", 1);
    cell(w / 2 + 8, "NAV", 0);
    var stn = getprop("/instrumentation/comm[0]/airport-id") or "";
    var typ = getprop("/instrumentation/comm[0]/station-type") or "";
    if (stn != "") text(strip, w / 2 - 12, 16, 12, string.uc(stn ~ " " ~ typ), CYAN, "right-baseline");
};

# ---------------------------------------------------------------- pages
# Nasal closures share their function's variables, so each loop-made callback gets its own frame here.
var keyCb = func(k) { return func { if (size(entry) < 7) entry ~= k; show("KEYPAD"); }; };
var legCb = func(i) { return func { var f = flightplan(); if (f != nil) f.current = i; show("FPL"); }; };
var dtoCb = func(id) { return func { directTo(id); show("MAP"); }; };
var pageCb = func(p) { return func show(p); };
var pageHome = func(g, w, h) {
    var items = [["MAP", func show("MAP")], ["FLIGHT PLAN", func show("FPL")], ["DIRECT-TO", func { entry = ""; entryTarget = "DTO"; show("KEYPAD"); }],
                 ["NEAREST", func show("NRST")], ["CDI: " ~ (getprop("/instrumentation/nav[0]/slaved-to-gps") ? "GPS" : "VLOC"),
                  func { setprop("/instrumentation/nav[0]/slaved-to-gps", !getprop("/instrumentation/nav[0]/slaved-to-gps")); show("HOME"); }]];
    var cols = 3; var bw = (w - 40) / cols; var bh = model == "750" ? 90 : 70;
    forindex (var i; items) {
        var x = 10 + math.mod(i, cols) * (bw + 10); var y = 12 + int(i / cols) * (bh + 12);
        button(g, x, y, bw, bh, items[i][0], items[i][1], 17);
    }
    var wp = getprop("/instrumentation/gps/wp/wp[1]/ID");
    if (wp != nil and wp != "") {
        var d = getprop("/instrumentation/gps/wp/wp[1]/distance-nm") or 0;
        var b = getprop("/instrumentation/gps/wp/wp[1]/bearing-mag-deg") or 0;
        text(g, 10, h - 12, 15, sprintf("Active: %s   %.1f nm   %03d°", wp, d, math.mod(b + 360, 360)), MAGENTA);
    }
};

var pageMap = func(g, w, h) {
    map = g.createChild("map");
    map.setController("Aircraft position");
    map.setRange(RANGES[rangeIdx]);
    map.setTranslation(w / 2, h * 0.62);
    map.setScreenRange(h * 0.55);
    map.set("clip", sprintf("rect(0, %d, %d, 0)", w, h));
    map.set("clip-frame", canvas.Element.PARENT);
    var r = func(name, vis=1) {
        call(func map.addLayer(factory: canvas.SymbolLayer, type_arg: name, visible: vis, priority: 4), [], nil, nil, var err = []);
        if (size(err)) note("map layer " ~ name ~ ": " ~ err[0]);
    };
    foreach (var l; ["APT", "VOR", "NDB", "FIX", "RTE", "WPT", "APS"]) r(l);
    text(g, 10, 22, 15, sprintf("%d nm", RANGES[rangeIdx]), WHITE, "left-baseline", FONT_B);
    text(g, w - 10, 22, 13, "HDG UP", GREY, "right-baseline");
    button(g, 10, h - 46, 60, 38, "-", func { rangeIdx = math.max(0, rangeIdx - 1); show("MAP"); }, 22);
    button(g, 80, h - 46, 60, 38, "+", func { rangeIdx = math.min(size(RANGES) - 1, rangeIdx + 1); show("MAP"); }, 22);
    stateN.setDoubleValue("map-range-nm", RANGES[rangeIdx]);
};

var pageFpl = func(g, w, h) {
    var fp = flightplan();
    if (fp == nil or fp.getPlanSize() == 0) {
        text(g, 14, 40, 16, "No flight plan. Load one in FlightGear's route manager,", AMBER);
        text(g, 14, 64, 16, "or use DIRECT-TO.", AMBER);
        return;
    }
    text(g, 14, 22, 13, "WAYPOINT", GREY); text(g, w - 180, 22, 13, "DTK", GREY, "right-baseline");
    text(g, w - 90, 22, 13, "DIS NM", GREY, "right-baseline"); text(g, w - 14, 22, 13, "ALT", GREY, "right-baseline");
    var rows = int((h - 40) / 28); var first = math.max(0, fp.current - 1);
    var y = 48;
    for (var i = first; i < fp.getPlanSize() and i < first + rows; i += 1) {
        var wp = fp.getWP(i);
        var c = (i == fp.current) ? MAGENTA : WHITE;
        var t = text(g, 14, y, 18, wp.wp_name, c, "left-baseline", FONT_B);
        text(g, w - 180, y, 16, sprintf("%03d°", math.mod((wp.leg_bearing or 0) - (getprop("/environment/magnetic-variation-deg") or 0) + 360, 360)), c, "right-baseline", MONO);
        text(g, w - 90, y, 16, sprintf("%.1f", wp.leg_distance or 0), c, "right-baseline", MONO);
        var alt = wp.alt_cstr;
        text(g, w - 14, y, 16, (alt == nil or alt <= 0) ? "" : sprintf("%d", alt), c, "right-baseline", MONO);
        t.addEventListener("click", legCb(i));
        y += 28;
    }
};

var findPlace = func(id) {
    id = string.uc(id);
    var a = airportinfo(id);
    if (a != nil and a.id == id) return {id: id, lat: a.lat, lon: a.lon, kind: "airport"};
    foreach (var f; [func findNavaidsByID(id), func findFixesByID(id)]) {
        var l = call(f, [], nil, nil, var err = []);
        if (l != nil and size(l)) {
            var pos = geo.aircraft_position(); var best = nil; var bd = 1e12;
            foreach (var n; l) {
                var d = pos.distance_to(geo.Coord.new().set_latlon(n.lat, n.lon));
                if (d < bd) { bd = d; best = n; }
            }
            return {id: id, lat: best.lat, lon: best.lon, kind: "navaid"};
        }
    }
    return nil;
};

var directTo = func(id) {
    var p = findPlace(id);
    if (p == nil) { stateN.setValue("message", id ~ " not found"); return 0; }
    setprop("/instrumentation/gps/scratch/ident", p.id);
    setprop("/instrumentation/gps/scratch/altitude-ft", 0);
    setprop("/instrumentation/gps/scratch/latitude-deg", p.lat);
    setprop("/instrumentation/gps/scratch/longitude-deg", p.lon);
    setprop("/instrumentation/gps/command", "direct");
    stateN.setValue("direct-to", p.id);
    stateN.setValue("message", "Direct to " ~ p.id);
    note("direct to " ~ p.id);
    return 1;
};

var pageKeypad = func(g, w, h) {
    var title = entryTarget == "DTO" ? "DIRECT-TO" : entryTarget ~ "1 STANDBY";
    text(g, 14, 26, 14, title, GREY);
    text(g, 160, 30, 26, entry ~ "_", CYAN, "left-baseline", MONO);
    var keys = (entryTarget == "DTO")
        ? ["A","B","C","D","E","F","G","H","I","J","K","L","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z","0","1","2","3","4","5","6","7","8","9"]
        : ["1","2","3","4","5","6","7","8","9",".","0"];
    var cols = (entryTarget == "DTO") ? 12 : 11;
    var kw = (w - 20) / cols; var kh = model == "750" ? 46 : 34;
    forindex (var i; keys) {
        var k = keys[i];
        button(g, 10 + math.mod(i, cols) * kw, 46 + int(i / cols) * (kh + 4), kw - 4, kh, k, keyCb(k), 16);
    }
    var y = 46 + (int((size(keys) - 1) / cols) + 1) * (kh + 4) + 4;
    button(g, 10, y, 110, kh, "BKSP", func { if (size(entry)) entry = substr(entry, 0, size(entry) - 1); show("KEYPAD"); });
    button(g, 130, y, 110, kh, "CANCEL", func show(entryTarget == "DTO" ? "HOME" : page == "KEYPAD" ? "HOME" : page));
    button(g, w - 170, y, 160, kh, entryTarget == "DTO" ? "ACTIVATE" : "ENTER", func {
        var ok = (entryTarget == "DTO") ? directTo(entry) : setStandby(entryTarget, entry);
        if (ok) show(entryTarget == "DTO" ? "MAP" : "HOME") else { stateN.setValue("message", "Check entry " ~ entry); show("KEYPAD"); }
    }, 16, GREEN);
    var m = stateN.getValue("message");
    if (m != nil and m != "") text(g, 14, h - 8, 13, m, AMBER);
};

var pageNrst = func(g, w, h) {
    var now = getprop("/sim/time/elapsed-sec") or 0;
    if (now - nearestT > 10 or !size(nearest)) {
        nearestT = now; nearest = [];
        var l = call(findAirportsWithinRange, [50], nil, nil, var err = []);
        if (l != nil) foreach (var a; l) { var cd = courseAndDistance(a); append(nearest, {apt: a, brg: cd[0], dist: cd[1]}); }
        nearest = sort(nearest, func(x, y) { x.dist - y.dist });
    }
    text(g, 14, 22, 13, "NEAREST AIRPORTS   (click for Direct-To)", GREY);
    var y = 48; var rows = int((h - 40) / 26);
    for (var i = 0; i < size(nearest) and i < rows; i += 1) {
        var n = nearest[i]; var id = n.apt.id;
        var t = text(g, 14, y, 18, id, CYAN, "left-baseline", FONT_B);
        text(g, 100, y, 14, substr(n.apt.name, 0, 30));
        text(g, w - 90, y, 16, sprintf("%03d°", math.mod(n.brg - (getprop("/environment/magnetic-variation-deg") or 0) + 360, 360)), WHITE, "right-baseline", MONO);
        text(g, w - 14, y, 16, sprintf("%.1f", n.dist), WHITE, "right-baseline", MONO);
        t.addEventListener("click", dtoCb(id));
        y += 26;
    }
};

var PAGES = {"HOME": pageHome, "MAP": pageMap, "FPL": pageFpl, "KEYPAD": pageKeypad, "NRST": pageNrst};

var show = func(p) {
    if (win == nil) build();
    if (p != "KEYPAD") stateN.setValue("message", "");
    page = p;
    stateN.setValue("page", p);
    var w = SIZES[model][0]; var h = SIZES[model][1];
    body.removeAllChildren();
    map = nil;
    var bh = h - 52 - 44;
    call(PAGES[p], [body, w, bh], nil, nil, var err = []);
    if (size(err)) { note("page " ~ p ~ ": " ~ err[0]); text(body, 14, 40, 15, "Page error: " ~ err[0], AMBER); }
    drawStrip();
};

var build = func {
    var w = SIZES[model][0]; var h = SIZES[model][1];
    win = canvas.Window.new([w, h], "dialog").setTitle("GPS nav/com (GTN-style, " ~ model ~ ")");
    # Closing the window with its X deletes it; forget it so the menu can open a new one.
    # The X (or a resize) deletes it, and the delete can come back a second time later: only the current window
    # may clear the state, or a new window would be marked hidden.
    win.del = func {
        var w = me;
        call(canvas.Window.del, [], me);
        if (win == w) { if (timer != nil) timer.stop(); win = nil; stateN.setBoolValue("visible", 0); }
    };
    cv = win.createCanvas().set("background", "#0b0d10");
    root = cv.createGroup();
    strip = root.createChild("group");
    body = root.createChild("group").setTranslation(0, 52);
    body.set("clip", sprintf("rect(52, %d, %d, 0)", w, h - 44)); body.set("clip-frame", canvas.Element.GLOBAL);
    var bar = root.createChild("group").setTranslation(0, h - 44);
    bar.createChild("path").rect(0, 0, w, 44).setColorFill(0.05, 0.06, 0.08);
    var bw = w / 4;
    forindex (var i; ["HOME", "MAP", "FPL", "NRST"]) {
        var p = ["HOME", "MAP", "FPL", "NRST"][i];
        button(bar, i * bw + 4, 4, bw - 8, 36, p == "NRST" ? "NEAREST" : p, pageCb(p), 15);
    }
    var xs = getprop("/sim/startup/xsize") or 1280;
    win.setPosition(xs - w - 20, 120);
    stateN.setValue("model", model);
};

var toggle = func {
    if (win != nil and isVisible()) { win.hide(); stateN.setBoolValue("visible", 0); timer.stop(); return; }
    show(page);
    win.show(); stateN.setBoolValue("visible", 1); timer.start();
};

var setModel = func(m) {
    if (!contains(SIZES, m)) return;
    var was = isVisible();
    if (win != nil) win.del();
    model = m; stateN.setValue("model", m);
    if (was) { show(page); win.show(); stateN.setBoolValue("visible", 1); timer.start(); }
};

var refresh = func {
    if (!isVisible()) return;
    if (page == "HOME" or page == "FPL" or page == "NRST") show(page) else drawStrip();
};

var main = func(addon) {
    globals["mgaGtn"] = {toggle: toggle, show: show, setModel: setModel, directTo: directTo, swap: swap,
                         setStandby: setStandby};
    timer = maketimer(2, func call(refresh, [], nil, nil, var err = []));
    stateN.setBoolValue("visible", 0);
    stateN.setValue("page", "HOME");
    note("ready (GTN menu)");
};
