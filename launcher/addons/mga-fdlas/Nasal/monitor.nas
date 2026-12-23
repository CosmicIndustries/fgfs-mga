# mga-fdlas landing monitor window (Ctrl-L). GPL-2.0-or-later.

var MW = 440;
var MH = 372;
var FONT = "LiberationFonts/LiberationSans-Regular.ttf";
var FONT_B = "LiberationFonts/LiberationSans-Bold.ttf";
var WHITE = [0.92, 0.92, 0.92];
var GREY = [0.62, 0.62, 0.62];
var CYAN = [0.45, 0.85, 1.0];
var AMBER = [1.0, 0.72, 0.2];
var GREEN = [0.35, 0.9, 0.35];

var win = nil;
var ui = nil;
var uiTimer = nil;

var fmt = func(v, f, scale = 1) { return v == nil ? "--" : sprintf(f, v * scale); };
var col = func(el, c) { el.setColor(c[0], c[1], c[2]); return el; };

var build = func {
    var x = getprop("/sim/startup/xsize") or 1280;
    win = canvas.Window.new([MW, MH], "dialog").set("title", "FDLAS landing monitor (Ctrl-L hides)");
    win.setPosition(x - MW - 20, 80);
    win.del = func {
        if (uiTimer != nil) uiTimer.stop();
        call(canvas.Window.del, [], me);
        win = nil; ui = nil;
        fdlasN.setBoolValue("monitor-visible", 0);
    };
    var c = win.createCanvas().set("background", "#15171ce8");
    var g = c.createGroup();
    var text = func(x, y, size, align = "left-baseline", font = nil) {
        return g.createChild("text").setFont(font or FONT).setFontSize(size).setAlignment(align).setTranslation(x, y);
    };
    ui = {};
    ui.title = col(text(12, 24, 15, "left-baseline", FONT_B).setText("FDLAS  LIVE"), WHITE);
    ui.rec = col(text(MW - 12, 24, 12, "right-baseline"), GREY);
    var labels = ["NORMAL", "LONG", "LATERAL"];
    ui.g = [];
    for (var i = 0; i < 3; i += 1) {
        var cx = 12 + i * 142;
        col(text(cx, 48, 11).setText(labels[i]), GREY);
        append(ui.g, col(text(cx, 80, 28, "left-baseline", FONT_B), CYAN));
    }
    ui.peak = col(text(12, 104, 13), WHITE);
    ui.rates = col(text(12, 126, 13), WHITE);
    ui.phase = col(text(12, 148, 13, "left-baseline", FONT_B), AMBER);
    g.createChild("path").moveTo(10, 160).lineTo(MW - 10, 160).setColor(0.4, 0.4, 0.45).setStrokeLineWidth(1);
    ui.lh = col(text(12, 182, 13, "left-baseline", FONT_B).setText("LAST LANDING"), WHITE);
    ui.l1 = col(text(12, 202, 13), WHITE);
    ui.l2 = col(text(12, 222, 13), WHITE);
    ui.l3 = col(text(12, 242, 13), GREEN);
    ui.l4 = col(text(12, 260, 12), GREY);
    ui.th = col(text(12, 284, 13, "left-baseline", FONT_B).setText("LAST TAKEOFF"), WHITE);
    ui.t1 = col(text(12, 304, 13), WHITE);
    ui.t2 = col(text(12, 324, 13), WHITE);
    var lim = (profile == nil or !contains(profile, "limitSink")) ? nil : profile.limitSink;
    col(text(12, MH - 30, 11).setText(lim == nil ? "Simulated data. No design limit is known for this aircraft: landings are"
                                                 : sprintf("Simulated data. %s gear design limit: %d ft/min sink at touchdown", profile.name, lim)), GREY);
    col(text(12, MH - 14, 11).setText(lim == nil ? "compared only with your own landings this session."
                                                 : "(14 CFR 23.473 / 27.725 from published weight and wing area)."), GREY);
    fdlasN.setBoolValue("monitor-visible", 1);
};

var refresh = func {
    if (win == nil or ui == nil) return;
    var c = live.cur;
    ui.g[0].setText(fmt(c.nz, "%+.2f g"));
    ui.g[1].setText(fmt(c.nx, "%+.2f g"));
    ui.g[2].setText(fmt(c.ny, "%+.2f g"));
    ui.peak.setText("Peak normal since reset: " ~ fmt(live.peakNz, "%.2f g") ~ "   (FDLAS menu resets it)");
    ui.rates.setText(sprintf("Roll %s   Pitch %s   Yaw %s",
        fmt(c.p, "%+.1f deg/s", R2D), fmt(c.q, "%+.1f deg/s", R2D), fmt(c.r, "%+.1f deg/s", R2D)));
    ui.phase.setText(live.phase ~ "   GS " ~ fmt(c.gs, "%.0f kt", MPS2KT) ~ "   IAS " ~ fmt(c.ias, "%.0f kt", MPS2KT));
    ui.rec.setText(recordingOn() ? sprintf("REC  %d samples", fdlasN.getValue("samples") or 0) : "NOT RECORDING");
    var L = live.lastLanding;
    if (L == nil) {
        ui.l1.setText("No landing yet.");
        ui.l2.setText(""); ui.l3.setText("");
    } else {
        ui.l1.setText(sprintf("Peak %s   sink %s   bounces %d%s",
            fmt(L.peakNz, "%.2f g"), fmt(L.sink, "%.0f ft/min", FPM), L.bounces,
            L.touchAndGo ? "   (touch-and-go)" : ""));
        ui.l2.setText(sprintf("Touchdown %s   pitch %s   side %s   %s",
            fmt(L.ias, "%.0f KIAS", MPS2KT), fmt(L.pitch, "%.1f deg", R2D), fmt(L.peakNy, "%.2f g"),
            L.noseFirst ? "NOSE WHEEL FIRST" : (L.noseSame ? "nose with mains" : "mains first")));
        if (!contains(L, "limitPct") or L.limitPct == nil) ui.l4.setText("");
        else {
            ui.l4.setText(sprintf("Sink %d%% of the gear's %d ft/min design limit%s", L.limitPct, L.limitSink,
                                  L.limitPct > 100 ? ": HARD LANDING, past what the gear is built for" : ""));
            col(ui.l4, L.limitPct > 100 ? AMBER : (L.limitPct > 75 ? WHITE : GREEN));
        }
        if (L.compared == 0) { ui.l3.setText("First landing this session: nothing to compare with yet."); col(ui.l3, GREY); }
        else {
            ui.l3.setText(sprintf("Firmer than %d of your %d other landings this session", L.rougherThan, L.compared));
            col(ui.l3, L.rougherThan * 2 > L.compared ? AMBER : GREEN);
        }
    }
    var T = live.lastTakeoff;
    if (T == nil) { ui.t1.setText("No takeoff yet."); ui.t2.setText(""); }
    else {
        ui.t1.setText(sprintf("Roll %s   rotate %s   lift-off %s",
            fmt(T.dist, "%.0f ft", M2FT), fmt(T.rotIas, "%.0f KIAS", MPS2KT), fmt(T.lofIas, "%.0f KIAS", MPS2KT)));
        ui.t2.setText(sprintf("Pitch at lift-off %s%s", fmt(T.lofPitch, "%.1f deg", R2D),
            T.skips ? sprintf("   skipped %d time(s) before lift-off", T.skips) : ""));
    }
};

var show = func {
    if (win == nil) {
        var err = [];
        call(build, [], nil, nil, err);
        if (size(err)) {
            logprint(LOG_ALERT, "mga-fdlas: could not open the monitor: ", err[0], " at line ", err[2] or "?");
            if (win != nil) win.del();
            return;
        }
    }
    refresh();
    if (uiTimer == nil) uiTimer = maketimer(0.2, refresh);
    uiTimer.start();
};

var hide = func {
    if (uiTimer != nil) uiTimer.stop();
    if (win != nil) win.del();
};

var toggle = func { if (win == nil) show(); else hide(); };
