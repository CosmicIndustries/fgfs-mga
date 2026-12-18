# mga-lightbar: swath guidance lightbar for ag flying (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
#
# What it does, like the GPS guidance units ag aircraft carry (Satloc, AgNav and others; this is an
# independent, generic design, no code or artwork from them):
#   - A/B (the button on the bar, or the Lightbar menu) at the start of the first pass marks A, at its end B.
#     A-B is swath 1.
#   - Every next swath is one swath width over, parallel to A-B. After B, the first turnaround picks the
#     side you turned to; each later turnaround steps one more swath that way (back to back).
#     A/B after B, or the +SW button, steps one swath by hand; -SW goes back one.
#   - The bar: 25 lights, the middle three green. Lights come on on the side to steer toward (fly to the
#     lights). One light is LED_FT of cross-track; the outer red lights mean you are off by 20 ft or more.
#   - Text: swath number and side, cross-track in feet (L/R of the line, i.e. which way to steer),
#     swath width and SPRAY ON/OFF from /controls/ag/spray.
# Swath widths are starting points (AT-502B 65 ft, AT-802 80 ft, others 50 ft); set the job's width with
# W+ / W- (5 ft steps). Values are in /sim/mga-lightbar/ for tests and the logbook.

var W = 560; var H = 118;
var N_LED = 25; var LED_FT = 1.6;
var FONT = "LiberationFonts/LiberationSans-Regular.ttf";
var FONT_B = "LiberationFonts/LiberationSans-Bold.ttf";
var MONO = "LiberationFonts/LiberationMono-Bold.ttf";
var FT2M = 0.3048;
var AG_AIRCRAFT = {"at502b": 65, "at802": 80, "G-164": 50, "Dromader": 60, "an2": 70};   # /sim/aircraft ids

var stateN = props.globals.getNode("/sim/mga-lightbar", 1);
var win = nil; var leds = []; var txt = {}; var timer = nil;
var s = {a: nil, b: nil, u: nil, n: nil, k: 0, step: 0, lastDir: 0, widthFt: 50};

# props.Node.getBoolValue() takes no path (it reads the node itself), so read the child with getValue().
var isVisible = func { return stateN.getValue("visible") ? 1 : 0; };
var note = func(t) { logprint(LOG_INFO, "mga-lightbar: ", t); };

# Flat x/y in metres east/north of A (fine for a field a few miles across).
var xy = func(c) {
    var d = s.a.distance_to(c); var brg = s.a.course_to(c) * D2R;
    return [d * math.sin(brg), d * math.cos(brg)];
};

var ledColor = func(i) {
    var off = abs(i - (N_LED - 1) / 2);
    if (off <= 1) return [0.2, 1.0, 0.3];
    if (off <= 7) return [1.0, 0.75, 0.15];
    return [1.0, 0.2, 0.15];
};

var build = func {
    win = canvas.Window.new([W, H], "dialog").setTitle("Swath guidance");
    win.del = func {
        var w = me;
        call(canvas.Window.del, [], me);
        if (win == w) { if (timer != nil) timer.stop(); win = nil; stateN.setBoolValue("visible", 0); }
    };
    var cv = win.createCanvas().set("background", "#101214");
    var root = cv.createGroup();
    leds = [];
    var x0 = 20; var dx = (W - 40) / N_LED;
    for (var i = 0; i < N_LED; i += 1) {
        var r = root.createChild("path").rect(x0 + i * dx + 2, 10, dx - 4, 26, {"border-radius": 4})
            .setColorFill(0.12, 0.12, 0.12).setColor(0.3, 0.3, 0.3).setStrokeLineWidth(1);
        append(leds, r);
    }
    var t = func(x, y, size, align, font=nil) {
        return root.createChild("text").setFont(font == nil ? FONT : font).setFontSize(size, 1)
            .setAlignment(align).setColor(0.93, 0.93, 0.93).setTranslation(x, y);
    };
    txt.swath = t(20, 66, 20, "left-baseline", FONT_B);
    txt.xtk = t(W / 2, 66, 24, "center-baseline", MONO);
    txt.spray = t(W - 20, 66, 18, "right-baseline", FONT_B);
    txt.info = t(20, 90, 14, "left-baseline").setColor(0.62, 0.64, 0.68);
    # Buttons
    var bx = 20; var bw = (W - 40) / 6;
    foreach (var b; [["A/B", func mark()], ["-SW", func step(-1)], ["+SW", func step(1)],
                     ["W-", func width(-5)], ["W+", func width(5)], ["CLR", func clear()]]) {
        var g = root.createChild("group");
        g.createChild("path").rect(bx + 3, 96, bw - 6, 18, {"border-radius": 3})
            .setColorFill(0.2, 0.22, 0.25).setColor(0.4, 0.42, 0.45).setStrokeLineWidth(1);
        g.createChild("text").setFont(FONT_B).setFontSize(12, 1).setAlignment("center-center")
            .setColor(0.93, 0.93, 0.93).setTranslation(bx + bw / 2, 105).setText(b[0]);
        var cb = b[1];
        g.addEventListener("click", cb);
        bx += bw;
    }
    var xs = getprop("/sim/startup/xsize") or 1280;
    win.setPosition(int((xs - W) / 2), 30);
};

var show = func(on) {
    if (on and win == nil) build();
    if (win != nil) { if (on) win.show() else win.hide(); }
    stateN.setBoolValue("visible", on);
    if (on) timer.start() else timer.stop();
};
var toggle = func { show(!isVisible()); };

var mark = func {
    var p = geo.aircraft_position();
    if (s.a == nil) {
        s.a = p; s.b = nil; s.k = 0; s.step = 0; s.lastDir = 0;
        stateN.setValue("state", "A");
        note("A marked");
    } elsif (s.b == nil) {
        if (s.a.distance_to(p) < 100) { stateN.setValue("message", "B too close to A (under 100 m)"); return; }
        s.b = p;
        var v = xy(p); var len = math.sqrt(v[0] * v[0] + v[1] * v[1]);
        s.u = [v[0] / len, v[1] / len];
        s.n = [-s.u[1], s.u[0]];             # left of A->B
        s.k = 0; s.step = 0; s.lastDir = 1;  # flying A->B when B is marked
        stateN.setValue("state", "AB");
        stateN.setDoubleValue("ab-heading-deg", geo.normdeg(math.atan2(s.u[0], s.u[1]) * R2D));
        note("B marked");
    } else {
        step(s.step == 0 ? 1 : s.step);
    }
    if (!isVisible()) show(1);
};

var step = func(d) {
    if (s.b == nil) return;
    s.k += d;
    stateN.setIntValue("swath-offset", s.k);
};

var width = func(d) {
    s.widthFt = math.clamp(s.widthFt + d, 10, 200);
    stateN.setDoubleValue("swath-width-ft", s.widthFt);
};

var clear = func {
    s.a = nil; s.b = nil; s.k = 0; s.step = 0; s.lastDir = 0;
    stateN.setValue("state", "NONE");
    stateN.setIntValue("swath-offset", 0);
};

var update = func {
    var spray = getprop("/controls/ag/spray") or 0;
    var lit = -1;
    if (s.b == nil) {
        txt.swath.setText(s.a == nil ? "Press A/B to mark A" : "Press A/B to mark B");
        txt.xtk.setText("");
        stateN.setDoubleValue("xtk-ft", 0);
    } else {
        var p = xy(geo.aircraft_position());
        var c = p[0] * s.n[0] + p[1] * s.n[1];             # metres left of the A-B line
        var gs = getprop("/velocities/groundspeed-kt") or 0;
        # Heading, not track: an ag pass crabs only a few degrees, and the FDM's track is noise when slow.
        var hdg = (getprop("/orientation/heading-deg") or 0) * D2R;
        var along = math.sin(hdg) * s.u[0] + math.cos(hdg) * s.u[1];
        var dir = along > 0.5 ? 1 : (along < -0.5 ? -1 : 0);
        if (gs > 40 and dir != 0 and s.lastDir != 0 and dir != s.lastDir) {
            # A turnaround: the first one picks the side, every one steps a swath that way.
            var e0 = c - s.k * s.widthFt * FT2M;
            if (s.step == 0) s.step = (e0 >= 0) ? 1 : -1;
            step(s.step);
        }
        if (dir != 0) s.lastDir = dir;
        var e = c - s.k * s.widthFt * FT2M;                 # >0: left of the swath line as seen from A to B
        # Steering is the pilot's: flying B to A, left of the line (seen from A) is the pilot's right.
        var eft = e / FT2M * (s.lastDir == 0 ? 1 : s.lastDir);   # >0: steer right
        lit = math.clamp(int(math.round(eft / LED_FT)), -(N_LED - 1) / 2, (N_LED - 1) / 2) + (N_LED - 1) / 2;
        var num = abs(s.k) + 1;
        var side = s.k == 0 ? "" : (s.k > 0 ? " L" : " R");
        txt.swath.setText(sprintf("SW %d%s", num, side));
        txt.xtk.setText(abs(eft) < 1 ? "ON LINE" : sprintf("%s %3d FT", eft > 0 ? "R" : "L", int(abs(eft) + 0.5)));
        stateN.setDoubleValue("xtk-ft", eft);    # + means steer right
        stateN.setIntValue("swath-number", num);
    }
    txt.spray.setText(spray ? "SPRAY ON" : "SPRAY OFF");
    if (spray) txt.spray.setColor(0.2, 1.0, 0.3) else txt.spray.setColor(0.62, 0.64, 0.68);
    txt.info.setText(sprintf("Swath width %d ft   %s", s.widthFt,
        s.b == nil ? "Fly the first pass: A at its start, B at its end" : "Steer toward the lights"));
    for (var i = 0; i < N_LED; i += 1) {
        var on = (lit >= 0) and ((lit < (N_LED - 1) / 2 and i >= lit and i <= (N_LED - 1) / 2)
              or (lit > (N_LED - 1) / 2 and i <= lit and i >= (N_LED - 1) / 2)
              or (lit == (N_LED - 1) / 2 and abs(i - lit) <= 1));
        var col = on ? ledColor(i) : [0.12, 0.12, 0.12];
        leds[i].setColorFill(col[0], col[1], col[2]);
    }
    stateN.setIntValue("lit-led", lit);
};

var main = func(addon) {
    globals["mgaLightbar"] = {toggle: toggle, mark: mark, step: step, width: width, clear: clear, show: show,
                              update: func update()};
    timer = maketimer(0.2, func call(update, [], nil, nil, var err = []) or (size(err) and note("update: " ~ err[0])));
    clear();
    var id = getprop("/sim/aircraft") or "";
    s.widthFt = contains(AG_AIRCRAFT, id) ? AG_AIRCRAFT[id] : 50;
    stateN.setDoubleValue("swath-width-ft", s.widthFt);
    stateN.setBoolValue("visible", 0);
    if (contains(AG_AIRCRAFT, id)) {
        setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) show(1); }, 1, 0);
    }
    note("ready (" ~ (contains(AG_AIRCRAFT, id) ? "ag aircraft, opens at start" : "Lightbar menu to open") ~ ")");
};
