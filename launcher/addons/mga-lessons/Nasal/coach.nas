# mga-lessons coach window (Ctrl-D): the lesson list, live targets and cues while you fly, and the
# debrief afterwards. GPL-2.0-or-later.

var CW = 460;
var CH = 470;
var FONT = "LiberationFonts/LiberationSans-Regular.ttf";
var FONT_B = "LiberationFonts/LiberationSans-Bold.ttf";
var WHITE = [0.92, 0.92, 0.92];
var GREY = [0.62, 0.62, 0.62];
var CYAN = [0.45, 0.85, 1.0];
var AMBER = [1.0, 0.72, 0.2];
var GREEN = [0.35, 0.9, 0.35];
var RED = [1.0, 0.42, 0.38];
var NLINES = 14;

var win = nil;
var ui = nil;
var uiTimer = nil;
var selected = 0;

var col = func(el, c) { el.setColor(c[0], c[1], c[2]); return el; };
var f0 = func(v) { return v == nil ? "--" : sprintf("%.0f", v); };
var f1 = func(v, tenths) { return v == nil ? "--" : sprintf(tenths ? "%.1f" : "%.0f", v); };

var build = func {
    var x = getprop("/sim/startup/xsize") or 1280;
    win = canvas.Window.new([CW, CH], "dialog").set("title", "Lesson coach (Ctrl-D hides)");
    win.setPosition(20, 80);
    win.del = func {
        if (uiTimer != nil) uiTimer.stop();
        call(canvas.Window.del, [], me);
        win = nil; ui = nil;
        lessonsN.setBoolValue("coach-visible", 0);
    };
    var c = win.createCanvas().set("background", "#15171ce8");
    var g = c.createGroup();
    var text = func(x, y, size, font = nil) {
        return g.createChild("text").setFont(font or FONT).setFontSize(size).setAlignment("left-baseline").setTranslation(x, y);
    };
    ui = {};
    ui.title = col(text(12, 26, 16, FONT_B), WHITE);
    ui.sub = col(text(12, 46, 12), GREY);
    ui.cue = col(text(12, 72, 14, FONT_B), AMBER);
    ui.cue.set("max-width", CW - 24);
    ui.lines = [];
    for (var i = 0; i < NLINES; i += 1) append(ui.lines, col(text(12, 120 + i * 21, 13), WHITE));
    ui.foot = col(text(12, CH - 14, 11), GREY);
    lessonsN.setBoolValue("coach-visible", 1);
};

var line = func(i, s, c = nil) {
    if (i >= NLINES) return;
    ui.lines[i].setText(s);
    col(ui.lines[i], c == nil ? WHITE : c);
};
var clearFrom = func(i) { for (var k = i; k < NLINES; k += 1) ui.lines[k].setText(""); };

var refresh = func {
    if (win == nil or ui == nil) return;
    var a = lessonsN.getValue("active") or "";
    if (a != "" and st != nil) {
        var d = st.def;
        ui.title.setText(d.title);
        ui.sub.setText("Phase: " ~ string.uc(st.phase) ~ (st.rw != nil ? "   " ~ st.rw.icao ~ " runway " ~ st.rw.id : ""));
        ui.cue.setText(st.cueText or "");
        var i = 0;
        if (d.type == "hold" and st.target == nil) {
            line(i, "Waiting until you're flying above 40 KIAS to take the targets", GREY); i += 2;
        } elsif (d.type == "hold") {
            line(i, sprintf("Target  %d ft   heading %03d   %d KIAS", st.target.alt, st.target.hdg, st.target.ias), CYAN); i += 1;
            var ad = lessonsN.getValue("live/alt-dev-ft"); var hd = lessonsN.getValue("live/hdg-dev-deg");
            var sd = lessonsN.getValue("live/ias-dev-kt");
            line(i, sprintf("Off by  %+d ft   %+d deg   %+d kt", ad or 0, hd or 0, sd or 0)); i += 1;
            line(i, sprintf("Drift   %+d ft/min   %+.0f deg/min", lessonsN.getValue("live/vs-trend-fpm") or 0,
                            lessonsN.getValue("live/turn-trend-dpm") or 0)); i += 1;
            var rem = lessonsN.getValue("live/remaining-s") or 0;
            line(i, sprintf("Time left  %d:%02d", int(rem / 60), int(math.mod(rem, 60))), GREY); i += 2;
        } elsif (d.type == "crosscountry") {
            line(i, sprintf("%s   cruise %d ft   planned %d kt", lessonsN.getValue("target/route") or "", d.xc.alt, d.xc.gs), CYAN); i += 1;
            var nx = lessonsN.getValue("live/next");
            if (st.phase == "armed") { line(i, sprintf("Course starts %d nm out from %s", d.xc.departNm, size(st.wps) ? st.wps[0].name : "?"), GREY); i += 1; }
            elsif (nx != nil and st.phase == "enroute") {
                var eta = lessonsN.getValue("live/next-eta-min") or 0;
                line(i, sprintf("Next  %s  %.1f nm   ETA in %s%d:%02d", nx, lessonsN.getValue("live/next-nm") or 0,
                                eta < 0 ? "-" : "", int(math.abs(eta)), int(math.mod(math.abs(eta) * 60, 60)))); i += 1;
                var xt = lessonsN.getValue("live/xtk-nm") or 0;
                line(i, sprintf("Course  %.1f nm %s", math.abs(xt), xt >= 0 ? "right" : "left"), math.abs(xt) < 1 ? GREEN : AMBER); i += 1;
            }
            foreach (var c; st.cps) {
                line(i, sprintf("%s  %.1f min %s ETA", c.name, math.abs(c.eta_error_min), c.eta_error_min >= 0 ? "after" : "before"),
                     math.abs(c.eta_error_min) <= 5 ? GREEN : AMBER); i += 1;
            }
            i += 1;
        } elsif (d.type == "approach") {
            line(i, sprintf("%s %.2f   course %03d   DA %d ft   intercept at %d ft", d.ap.ident, d.ap.freq, d.ap.crs,
                            d.ap.da, d.ap.faf), CYAN); i += 1;
            var ln = lessonsN.getValue("live/loc-norm"); var gn = lessonsN.getValue("live/gs-norm");
            if (st.phase != "armed" and ln != nil) {
                var sc = func(v) { return sprintf("%3d%% %s", math.abs(v) * 100, v >= 0 ? "+" : "-"); };
                line(i, sprintf("Localizer %s   glideslope %s   (full scale 100%%)", sc(ln), sc(gn)),
                     (math.abs(ln) <= 0.75 and math.abs(gn) <= 0.75) ? GREEN : AMBER); i += 1;
                var s = st.lastS;
                if (s != nil) { line(i, sprintf("Now  %d KIAS   %+d ft/min   %d ft above the DA", s.ias, s.vsFpm,
                                                lessonsN.getValue("live/above-da-ft") or 0)); i += 1; }
            } elsif (st.phase == "armed") { line(i, "Tune and identify the localizer, then turn inbound", GREY); i += 1; }
            i += 1;
        } elsif (d.type == "autorotation") {
            var cb = func(m) { foreach (var c; d.criteria) if (c.phase == "glide" and c.metric == m and c.kind == "band") return c; return nil; };
            var ib = cb("ias-kt"); var rb = cb("rotor-rpm-pct");
            line(i, sprintf("Glide %s KIAS   rotor %s..%s%%   landing point %d ft past the threshold",
                            ib == nil ? "--" : f0(ib.target), rb == nil ? "--" : f0(rb.target + rb.low),
                            rb == nil ? "--" : f0(rb.target + rb.high), d.auto.aim), CYAN); i += 1;
            var s = st.lastS;
            if (s != nil) {
                var pct = lessonsN.getValue("live/rotor-rpm-pct");
                var tp = lessonsN.getValue("live/to-point-ft");
                line(i, sprintf("Now  %d ft AGL   %d KIAS   rotor %s%%   %s", s.agl, s.ias, pct == nil ? "--" : f0(pct),
                                tp == nil ? "" : sprintf("%d ft to the point", tp))); i += 1;
            }
            if (st.phase == "armed") { line(i, "Power off (as the brief says) to start the autorotation", GREY); i += 1; }
            i += 1;
        } else {
            var tpa = st.tpaFt == nil ? "" : sprintf("%d ft MSL", math.round(st.tpaFt / 10) * 10);
            line(i, sprintf("Pattern %s (%d AGL) %s traffic   aim %d ft past the threshold", tpa, d.pattern.tpa,
                            d.pattern.direction, d.pattern.aim), CYAN); i += 1;
            var s = st.lastS;
            if (s != nil) {
                line(i, sprintf("Now  %s ft above field   %d KIAS   %+d ft/min", f0(lessonsN.getValue("live/above-field-ft")),
                                s.ias, s.vsFpm)); i += 1;
            }
            i += 1;
        }
        # running status of each band criterion in this phase
        foreach (var c; d.criteria) {
            if (c.kind != "band" or !c.graded) continue;
            var key = c.phase ~ ":" ~ c.metric;
            if (!contains(st.series, key) or !size(st.series[key])) continue;
            var target = c.target;
            if (c.targetFrom == "tpa") target = d.pattern.tpa;
            elsif (c.targetFrom == "median") {
                var vals = [];
                foreach (var x; st.series[key]) append(vals, x[0]);
                target = median(vals);
            }
            var b = evalBand(st.series[key], target, c.low, c.high, c.passFraction);
            line(i, sprintf("%s  %d%% in tolerance so far", c.label, b.fraction * 100), b.pass ? GREEN : AMBER);
            i += 1;
        }
        foreach (var n; st.notes) { line(i, n, GREY); i += 1; }
        clearFrom(i);
        ui.foot.setText("Lesson menu: Stop lesson. Results go to Export/mga-lessons.");
        return;
    }
    ui.cue.setText("");
    if (lastResult != nil) { debrief(lastResult); return; }
    ui.title.setText("Lessons");
    ui.sub.setText("Lesson menu: Next lesson picks, Start selected lesson starts it");
    var i = 0;
    forindex (var k; order) {
        var d = defs[order[k]];
        line(i, (k == selected ? "> " : "   ") ~ d.title, k == selected ? CYAN : WHITE);
        i += 1;
    }
    if (size(order) and selected < size(order)) {
        i += 1;
        line(i, defs[order[selected]].brief, GREY);
        ui.lines[i].set("max-width", CW - 24);
        i += 1;
    }
    clearFrom(i);
    ui.foot.setText("Your own lessons: copy a file from the add-on's lessons folder to Export/mga-lessons/lessons.");
};

var debrief = func(r) {
    ui.title.setText(r.lesson.title);
    var g = r.grade == "meets-standard" ? "Meets the standard" : (r.grade == "not-yet" ? "Not yet" : string.uc(r.grade));
    ui.sub.setText(sprintf("%s   score %s   (%s)", g, r.score == nil ? "--" : sprintf("%.0f", r.score), r.outcome));
    var i = 0;
    foreach (var c; r.criteria) {
        if (i >= NLINES) break;
        var v = c.value;
        var vs = v == nil ? "--" : (c.kind == "band" ? sprintf("%d%% in %s..%s %s", (c.fraction or 0) * 100, f1(c.min, c.max - c.min < 10), f1(c.max, c.max - c.min < 10), c.unit)
                                                       : sprintf("%s %s", isnum(v) ? sprintf(c.unit == "g" ? "%.2f" : "%.0f", v) : v, c.unit));
        if (c.id == "mains-first") vs = v == nil ? "--" : (v ? "nose wheel first" : "yes");
        var mark = c.kind == "report" or c.graded.__json != "true" ? "   " : (c.pass.__json == "true" ? "OK " : "-- ");
        var colr = c.kind == "report" or c.graded.__json != "true" ? GREY : (c.pass.__json == "true" ? GREEN : RED);
        line(i, mark ~ c.label ~ ":  " ~ vs, colr);
        i += 1;
    }
    clearFrom(i);
    ui.foot.setText(r.file == nil ? "Result not saved (see the log)" : "Saved: " ~ r.file);
};

var show = func {
    if (win == nil) {
        var err = [];
        call(build, [], nil, nil, err);
        if (size(err)) {
            logprint(LOG_ALERT, "mga-lessons: could not open the coach: ", err[0], " at line ", err[2] or "?");
            if (win != nil) win.del();
            return;
        }
    }
    refresh();
    if (uiTimer == nil) uiTimer = maketimer(0.25, func {
        var err = [];
        call(refresh, [], nil, nil, err);
        if (size(err)) { uiTimer.stop(); logprint(LOG_ALERT, "mga-lessons: coach window: ", err[0], " line ", err[2] or "?"); }
    });
    uiTimer.start();
};
var hide = func {
    if (uiTimer != nil) uiTimer.stop();
    if (win != nil) win.del();
};
var toggle = func { if (win == nil) show(); else hide(); };

var nextLesson = func {
    if (!size(order)) return;
    lastResult = nil;
    selected = math.mod(selected + 1, size(order));
    gui.popupTip("Lesson: " ~ defs[order[selected]].title, 2);
    show();
};
var startSelected = func {
    if (!size(order)) return;
    lastResult = nil;
    start(order[selected]);
    show();
};
