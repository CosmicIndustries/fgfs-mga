# mga-wxradar: weather-radar screen (fgfs-mga, GPL-2.0-or-later), 2026-12-17, live weather 2026-12-23.
#
# A 120-degree radar picture (PPI) drawn on a Canvas. The antenna sweeps left and right one 2-degree line at a
# time (about 3 s a side). Two sources (/instrumentation/mga-wxradar/source):
#   live (default)  FlightGear's own rain and snow, worked out by live.nas: Advanced Weather's rain volumes
#                   (the storms and showers you can see), or with basic weather the METAR rain around you.
#   synthetic       the instructor's storm cells, worked out by solver.nas; the screen says SIMULATED.
# Controls (properties under /instrumentation/mga-wxradar, also on the Radar menu and the window's buttons):
#   mode OFF / STBY / WX, range-nm 10 20 40 80, tilt-deg -15..+15, gain-db -10..+10 (0 = calibrated).
# Cells: /instrumentation/mga-wxradar/scenario/cell[n] (cell-id, latitude-deg, longitude-deg, radius-m,
# base-altitude-m, top-altitude-m, reflectivity-dbz, attenuation-db-per-km, hydrometeor), source "synthetic".

var W = 560; var H = 530;
var CX = 280; var CY = 455; var R = 400;
var SPAN = 60;          # degrees each side of the nose
var STEP = 2;           # degrees per radial
var RANGES = [10, 20, 40, 80];
var FONT = "LiberationFonts/LiberationSans-Regular.ttf";
var FONT_B = "LiberationFonts/LiberationSans-Bold.ttf";
var NM = 1852.0;
var FT = 0.3048;
# Same colours as aircraft/weather/render_ppi.py, by level(): green, yellow, orange, red.
var COLOURS = [[0.333, 0.659, 0.420], [0.839, 0.784, 0.290], [0.863, 0.529, 0.247], [0.784, 0.302, 0.302]];

var root = props.globals.getNode("/instrumentation/mga-wxradar", 1);
var cellsN = root.getNode("scenario", 1);
var win = nil;
var cv = nil;
var ui = nil;
var timer = nil;
var radial = 0;          # index of the next radial to draw
var dir = 1;
var nrad = 2 * SPAN / STEP + 1;

var note = func(t) { logprint(LOG_INFO, "mga-wxradar: ", t); };

var initProps = func {
    if (root.getValue("mode") == nil) root.setValue("mode", "WX");
    if (root.getValue("range-nm") == nil) root.setIntValue("range-nm", 40);
    if (root.getValue("tilt-deg") == nil) root.setDoubleValue("tilt-deg", 0.0);
    if (root.getValue("gain-db") == nil) root.setDoubleValue("gain-db", 0.0);
    if (root.getValue("source") == nil) root.setValue("source", "live");
    root.setValue("status", "no cells");
};

var num0 = func(n, name, dflt) { var v = num(n.getValue(name)); return v == nil ? dflt : v; };

# Cells as the solver wants them: local east/north from the aircraft. Bad cells are skipped and counted.
var localCells = func {
    var out = [];
    var bad = 0;
    if ((cellsN.getValue("source") or "synthetic") != "synthetic") { root.setValue("status", "scenario is not synthetic"); return out; }
    var ac = geo.aircraft_position();
    foreach (var c; cellsN.getChildren("cell")) {
        var lat = num(c.getValue("latitude-deg"));
        var lon = num(c.getValue("longitude-deg"));
        var rad = num(c.getValue("radius-m"));
        var base = num(c.getValue("base-altitude-m"));
        var top = num(c.getValue("top-altitude-m"));
        var dbz = num(c.getValue("reflectivity-dbz"));
        var att = num0(c, "attenuation-db-per-km", 0.0);
        if (lat == nil or lon == nil or rad == nil or base == nil or top == nil or dbz == nil
            or rad <= 0 or top <= base or dbz < -20 or dbz > 80 or att < 0 or math.abs(lat) > 90 or math.abs(lon) > 180) {
            bad += 1;
            continue;
        }
        var p = geo.Coord.new().set_latlon(lat, lon, 0);
        var d = ac.distance_to(p);
        var crs = ac.course_to(p) * DEG;
        append(out, {east: d * math.sin(crs), north: d * math.cos(crs), radius: rad, base: base, top: top,
                     dbz: dbz, atten: att, hydro: c.getValue("hydrometeor") or "rain", id: c.getValue("cell-id") or "cell"});
    }
    root.setIntValue("bad-cells", bad);
    root.setValue("status", size(out) ? sprintf("%d cell%s", size(out), size(out) == 1 ? "" : "s") : "no cells");
    return out;
};

var xy = func(range_px, ang) {
    var a = ang * DEG;
    return [CX + math.sin(a) * range_px, CY - math.cos(a) * range_px];
};

var text = func(g, x, y, size, align, str, bold=0, c=nil) {
    if (c == nil) c = [0.9, 0.9, 0.9];
    return g.createChild("text").setFont(bold ? FONT_B : FONT).setFontSize(size, 1).setAlignment(align)
        .setColor(c[0], c[1], c[2]).setTranslation(x, y).setText(str);
};

var drawFrame = func(g) {
    var arc = g.createChild("path").setColor(0.55, 0.75, 0.9).setStrokeLineWidth(1);
    for (var k = 1; k <= 4; k += 1) {
        var r = R * k / 4;
        var p0 = xy(r, -SPAN);
        arc.moveTo(p0[0], p0[1]);
        for (var a = -SPAN + 4; a <= SPAN; a += 4) { var p = xy(r, a); arc.lineTo(p[0], p[1]); }
    }
    foreach (var a; [-60, -30, 0, 30, 60]) {
        var p = xy(R, a);
        arc.moveTo(CX, CY).lineTo(p[0], p[1]);
    }
    ui.rings = [];
    for (var k = 1; k <= 4; k += 1) {
        var p = xy(R * k / 4, -SPAN);
        append(ui.rings, text(g, p[0] - 4, p[1], 13, "right-center", "", 0, [0.55, 0.75, 0.9]));
    }
    # own aircraft
    g.createChild("path").moveTo(CX, CY - 10).lineTo(CX - 7, CY + 6).lineTo(CX + 7, CY + 6).close()
        .setColorFill(1, 1, 1).setColor(1, 1, 1);
};

var buildUI = func(c) {
    ui = {synText: ""};
    var g = c.createGroup();
    ui.echoes = g.createChild("group");
    ui.radials = [];
    for (var i = 0; i < nrad; i += 1) append(ui.radials, ui.echoes.createChild("group"));
    drawFrame(g);
    ui.sweep = g.createChild("path").setColor(0.7, 1, 0.7).setStrokeLineWidth(1.5);
    ui.head = text(g, 10, 20, 15, "left-baseline", "", 1, [0.4, 1, 0.4]);
    ui.state = text(g, W - 10, 20, 14, "right-baseline", "");
    ui.syn = text(g, 10, 42, 13, "left-baseline", "", 0, [1, 0.75, 0.2]);
    ui.cells = text(g, W - 10, 42, 13, "right-baseline", "");
    ui.legend = g.createChild("group");
    var lx = 10;
    var names = ["<20", "20-30", "30-40", "40+"];
    forindex (var i; COLOURS) {
        var col = COLOURS[i];
        ui.legend.createChild("path").rect(lx, H - 22, 14, 12).setColorFill(col[0], col[1], col[2]).setColor(col[0], col[1], col[2]);
        text(ui.legend, lx + 18, H - 12, 12, "left-baseline", names[i] ~ " dBZ");
        lx += 82;
    }
    ui.stby = text(g, CX, CY - R / 2, 28, "center-center", "", 1, [0.9, 0.9, 0.9]);
};

# Draws one radial: gates that share a colour level are joined into one band.
var drawRadial = func(i, cells, cfg, px_per_m) {
    var grp = ui.radials[i];
    grp.removeAllChildren();
    var ang = -SPAN + i * STEP;
    cfg.az_offset_deg = ang;
    var gates = (root.getValue("source") == "synthetic") ? scanAzimuth(cells, cfg) : scanLive(cells, cfg);
    var gain = num(root.getValue("gain-db")) or 0;
    var runLevel = -1; var runStart = 0;
    var flush = func(lv, r0, r1) {
        if (lv < 0) return;
        var c = COLOURS[lv];
        var a0 = ang - STEP / 2; var a1 = ang + STEP / 2;
        var p1 = xy(r0 * px_per_m, a0); var p2 = xy(r1 * px_per_m, a0);
        var p3 = xy(r1 * px_per_m, a1); var p4 = xy(r0 * px_per_m, a1);
        grp.createChild("path").moveTo(p1[0], p1[1]).lineTo(p2[0], p2[1]).lineTo(p3[0], p3[1]).lineTo(p4[0], p4[1]).close()
            .setColorFill(c[0], c[1], c[2]).setColor(c[0], c[1], c[2]).setStrokeLineWidth(0.5);
    };
    var lvl = -1;
    forindex (var k; gates) {
        var gt = gates[k];
        lvl = -1;
        if (gt != nil and gt.dbz + gain > 0) lvl = level(gt.dbz + gain);
        if (lvl != runLevel) {
            flush(runLevel, runStart, k * cfg.gate_m);
            runLevel = lvl; runStart = k * cfg.gate_m;
        }
    }
    flush(runLevel, runStart, fmin(size(gates) * cfg.gate_m, cfg.max_range_m));
    var p = xy(R, ang);
    ui.sweep.reset().moveTo(CX, CY).lineTo(p[0], p[1]);
};

var cfgNow = func {
    var rng = (num(root.getValue("range-nm")) or 40) * NM;
    return {own_alt_m: (getprop("/position/altitude-ft") or 0) * FT,
            heading_deg: getprop("/orientation/heading-deg") or 0,
            az_offset_deg: 0, tilt_deg: num(root.getValue("tilt-deg")) or 0,
            max_range_m: rng, gate_m: rng / 120, hbw_deg: 3.0, vbw_deg: 3.0};
};

var cached = nil;   # cells for the current sweep
var tick = func {
    if (ui == nil) return;
    var mode = root.getValue("mode") or "WX";
    var rng = num(root.getValue("range-nm")) or 40;
    ui.head.setText(sprintf("%s   %d NM   TILT %+.1f", mode, rng, num(root.getValue("tilt-deg")) or 0));
    var gain = num(root.getValue("gain-db")) or 0;
    ui.state.setText(gain == 0 ? "GAIN CAL" : sprintf("GAIN %+.0f dB", gain));
    forindex (var k; ui.rings) ui.rings[k].setText(sprintf("%g", rng * (k + 1) / 4));
    if (mode != "WX") {
        ui.echoes.hide(); ui.sweep.hide();
        ui.stby.setText(mode == "OFF" ? "RADAR OFF" : "STANDBY");
        return;
    }
    ui.stby.setText(""); ui.echoes.show(); ui.sweep.show();
    # a new set of cells and aircraft position at each end of the sweep, like a real antenna's refresh
    if (cached == nil or radial == 0 or radial == nrad - 1) {
        if (root.getValue("source") == "synthetic") {
            cached = localCells();
            ui.synText = "SIMULATED: instructor storm cells, not real weather";
            ui.syn.setText(ui.synText);
            ui.syn.setColor(1, 0.75, 0.2);
        } else {
            var lv = liveRegions(rng * NM);
            cached = lv.regions;
            root.setValue("status", lv.note);
            root.setValue("live-source", lv.source);
            root.setIntValue("live-regions", size(lv.regions));
            var wx = weatherSource();
            root.setValue("weather-source", wx);
            ui.synText = "LIVE: " ~ lv.source ~ ", " ~ wx;
            ui.syn.setText(ui.synText);
            # live METAR in green, set weather in amber: the picture is only as real as the weather behind it
            if (find("METAR ", wx) == 0) ui.syn.setColor(0.4, 1, 0.4); else ui.syn.setColor(1, 0.75, 0.2);
        }
    }
    # The two status texts share one line: shorten the right one so they never run into each other
    # (13 px Liberation Sans is about 6.5 px a character; the window is 560 px).
    var st = root.getValue("status") or "";
    var room = int((W - 40) / 6.5) - size(ui.synText);
    if (size(st) > room) st = string.replace(string.replace(st, " in range", ""), "rain/snow ", "");
    if (size(st) > room) st = "";
    ui.cells.setText(st);
    var cfg = cfgNow();
    drawRadial(radial, cached, cfg, R / cfg.max_range_m);
    radial += dir;
    if (radial >= nrad) { radial = nrad - 2; dir = -1; }
    if (radial < 0) { radial = 1; dir = 1; }
    root.setIntValue("sweeps", (root.getValue("sweeps") or 0) + (radial == 0 or radial == nrad - 1 ? 1 : 0));
};

var buttons = func(c) {
    # Plain-text buttons along the bottom right; the Radar menu has the same actions.
    var g = c.createGroup();
    var bx = W - 10;
    foreach (var b; [["RNG+", func range(1)], ["RNG-", func range(-1)], ["TILT+", func tilt(1)], ["TILT-", func tilt(-1)],
                     ["MODE", func mode()]]) {
        var t = text(g, bx, H - 38, 13, "right-baseline", b[0], 1, [0.4, 0.85, 1]);
        var f = b[1];
        t.addEventListener("click", f);
        bx -= 56;
    }
};

var range = func(d) {
    var r = num(root.getValue("range-nm")) or 40;
    var i = 0;
    forindex (var k; RANGES) if (RANGES[k] == r) i = k;
    i = fmax(0, fmin(size(RANGES) - 1, i + d));
    root.setIntValue("range-nm", RANGES[i]);
    clear();
};
var tilt = func(d) {
    var t = (num(root.getValue("tilt-deg")) or 0) + d;
    root.setDoubleValue("tilt-deg", fmax(-15, fmin(15, t)));
};
var mode = func {
    var m = root.getValue("mode") or "WX";
    root.setValue("mode", m == "WX" ? "STBY" : (m == "STBY" ? "OFF" : "WX"));
};
var clear = func { if (ui != nil) foreach (var g; ui.radials) g.removeAllChildren(); };

var open = func {
    if (win != nil) return;
    win = canvas.Window.new([W, H], "dialog").set("title", "Weather radar - Ctrl-Y hides");
    win.del = func { if (timer != nil) timer.stop(); call(canvas.Window.del, [], me); win = nil; ui = nil; root.setBoolValue("visible", 0); };
    cv = win.createCanvas().set("background", "#000000ff");
    cv.setColorBackground(0, 0, 0, 1);
    buildUI(cv);
    buttons(cv);
    radial = 0; dir = 1; cached = nil;
    if (timer == nil) timer = maketimer(0.05, tick);
    timer.start();
    root.setBoolValue("visible", 1);
};
var close = func { if (win != nil) win.del(); };
var toggle = func { if (win == nil) open(); else close(); };

# Instructor shortcut: one practice cell 15 NM ahead on the current heading, 3 NM across, surface to 30,000 ft,
# 45 dBZ (a strong rain cell), so the radar can be practised with no scenario file.
var practiceCell = func {
    var p = geo.aircraft_position();
    p.apply_course_distance(getprop("/orientation/heading-deg") or 0, 15 * NM);
    var n = size(cellsN.getChildren("cell"));
    var c = cellsN.getNode("cell[" ~ n ~ "]", 1);
    cellsN.setValue("source", "synthetic");
    c.setValue("cell-id", "practice-" ~ (n + 1));
    c.setDoubleValue("latitude-deg", p.lat());
    c.setDoubleValue("longitude-deg", p.lon());
    c.setDoubleValue("radius-m", 1.5 * NM);
    c.setDoubleValue("base-altitude-m", 0);
    c.setDoubleValue("top-altitude-m", 30000 * FT);
    c.setDoubleValue("reflectivity-dbz", 45);
    c.setDoubleValue("attenuation-db-per-km", 2);
    c.setValue("hydrometeor", "rain");
    root.setValue("source", "synthetic");
    cached = nil; clear();
    note("practice cell " ~ (n + 1) ~ " placed 15 NM ahead (radar switched to instructor cells)");
};
var clearCells = func { cellsN.removeChildren("cell"); cached = nil; clear(); };
# Back to FlightGear's own weather, or over to the instructor's cells.
var useLive = func { root.setValue("source", "live"); cached = nil; clear(); note("showing FlightGear's weather"); };
var useSynthetic = func { root.setValue("source", "synthetic"); cached = nil; clear(); note("showing the instructor's cells"); };

# Loads a scenario file (PropertyList XML from tools/scenario_to_xml.py) into the scenario node.
var loadScenario = func(path) {
    var n = call(io.read_properties, [path], nil, nil, var err = []);
    if (n == nil or size(err)) {
        logprint(LOG_ALERT, "mga-wxradar: could not read ", path, " (it must be under ~/.fgfs or an add-on folder)");
        root.setValue("status", "scenario not readable");
        return 0;
    }
    if ((n.getValue("source") or "") != "synthetic") { logprint(LOG_ALERT, "mga-wxradar: ", path, " is not a synthetic scenario"); return 0; }
    cellsN.removeAllChildren();
    props.copy(n, cellsN);
    root.setValue("source", "synthetic");
    cached = nil;
    note("loaded " ~ path ~ " (" ~ size(cellsN.getChildren("cell")) ~ " cells)");
    return 1;
};

# FlightGear only lets Nasal read files under FG_ROOT, FG_HOME (~/.fgfs), aircraft and add-on folders, so a
# scenario file must sit in one of those. A bare name (no "/") means this add-on's scenarios folder.
var addonBase = "";
var scenarioPath = func(f) {
    if (find("/", f) < 0) return addonBase ~ "/scenarios/" ~ f;
    return f;
};

var init = func(base) {
    addonBase = base;
    initProps();
    var f = getprop("/instrumentation/mga-wxradar/scenario-file");
    if (f != nil and f != "") loadScenario(scenarioPath(f));
};
