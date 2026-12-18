# mga-career window: balance, this flight's Hobbs and rental, savings goals, the last
# transactions and the Bigfoot hunt. GPL-2.0-or-later.

var WW = 440;
var WH = 400;
var FONT = "LiberationFonts/LiberationSans-Regular.ttf";
var FONT_B = "LiberationFonts/LiberationSans-Bold.ttf";
var WHITE = [0.92, 0.92, 0.92];
var GREY = [0.62, 0.62, 0.62];
var CYAN = [0.45, 0.85, 1.0];
var AMBER = [1.0, 0.72, 0.2];
var GREEN = [0.35, 0.9, 0.35];
var RED = [1.0, 0.42, 0.38];
var NL = 15;

var win = nil;
var ui = nil;
var uiTimer = nil;

var colr = func(el, c) { el.setColor(c[0], c[1], c[2]); return el; };

var build = func {
    win = canvas.Window.new([WW, WH], "dialog").set("title", "Career");
    win.setPosition(20, 560);
    win.del = func {
        if (uiTimer != nil) uiTimer.stop();
        call(canvas.Window.del, [], me);
        win = nil; ui = nil;
    };
    var c = win.createCanvas().set("background", "#15171ce8");
    var g = c.createGroup();
    var text = func(x, y, size, font = nil) {
        return g.createChild("text").setFont(font or FONT).setFontSize(size).setAlignment("left-baseline").setTranslation(x, y);
    };
    ui = {};
    ui.bal = colr(text(12, 30, 22, FONT_B), GREEN);
    ui.sub = colr(text(12, 50, 12), GREY);
    ui.lines = [];
    for (var i = 0; i < NL; i += 1) append(ui.lines, colr(text(12, 78 + i * 20, 13), WHITE));
};

var row = func(i, s, c = nil) {
    if (i >= NL) return;
    ui.lines[i].setText(s);
    colr(ui.lines[i], c == nil ? WHITE : c);
};

var refresh = func {
    if (win == nil or ui == nil) return;
    var on = enabled();
    ui.bal.setText(money(balance()));
    colr(ui.bal, balance() < 0 ? RED : GREEN);
    ui.sub.setText(on ? sprintf("Career on. Home field %s. Hobbs %.1f total.", stateN.getValue("home-field") or "",
                                hobbsTenths(stateN.getValue("hobbs-hours") or 0) / 10)
                      : "Career off: Career > Start career to earn and pay.");
    var i = 0;
    if (on and hobbsAtStart != nil) {
        var r = rentalRate();
        var h = (stateN.getValue("hobbs-hours") or 0);
        var b = rentalBill(hobbsAtStart, h, r.rate);
        row(i, sprintf("This flight: %s, %.1f Hobbs so far, %s at %s/hr", r.name, b.tenths / 10, money(b.cents), money(cents(r.rate))), CYAN);
    } else row(i, "Engine off: no rental running.", GREY);
    i += 2;
    row(i, "Saving for", GREY); i += 1;
    foreach (var gl; rates.goals) {
        if (owned(gl.id)) row(i, sprintf("  %s: yours, at %s", gl.name, stateN.getValue("home-field") or ""), GREEN);
        else {
            var p = cents(gl.price);
            var pct = p > 0 ? 100 * balance() / p : 100;
            row(i, sprintf("  %s: %s, %d%% there", gl.name, money(p), pct < 0 ? 0 : (pct > 100 ? 100 : pct)), pct >= 100 ? AMBER : WHITE);
        }
        i += 1;
    }
    i += 1;
    if (hunt != nil) {
        row(i, "Bigfoot hunt: " ~ hint(), AMBER); i += 1;
        row(i, sprintf("  Photos %d, best %s", size(hunt.photos), hunt.best == nil ? "none" : hunt.best.grade), AMBER); i += 2;
    }
    row(i, "Last transactions", GREY); i += 1;
    foreach (var l; recent) {
        if (i >= NL) break;
        row(i, sprintf("  %s  %s", money(l.amount_cents), l.memo), l.amount_cents < 0 ? RED : WHITE);
        i += 1;
    }
    for (var k = i; k < NL; k += 1) ui.lines[k].setText("");
};

var show = func {
    if (win == nil) build();
    refresh();
    if (uiTimer == nil) uiTimer = maketimer(1, refresh);
    uiTimer.start();
};
var toggle = func { if (win != nil) win.del(); else show(); };
