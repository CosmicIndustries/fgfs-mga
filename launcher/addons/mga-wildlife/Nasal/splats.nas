# mga-wildlife splats: insects on the windshield (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
# Loaded into namespace mgaWildlife as `splats`. Each splat is fixed to the windshield: it is kept as
# an angle from the nose (azimuth right-positive, elevation up-positive, degrees, seen from the pilot)
# and drawn on a screen overlay that follows the view, only from the cockpit view. Works the same for
# every aircraft without touching its model.
# Sizes: midge and small-fly splats 3-10 mm, a dragonfly much bigger, seen from about 0.8 m
# (ENGINEERING ESTIMATES). Smears run up the glass with the airflow.
# They stay until you clean the windshield on the ground with the aircraft stopped, as in life.

var MAX = 300;
var WINDSHIELD = { az: [-32, 32], el: [-6, 16] };   # PA-28-class field of the glass (estimate)
var group = nil;
var items = [];
var light = 1.0;
var t_light = 0;
var seed = 7;
var r = func { seed = math.mod(seed * 1103515245 + 12345, 2147483648); return seed / 2147483648.0; };

var COLOURS = [[0.78, 0.74, 0.40], [0.62, 0.55, 0.30], [0.45, 0.38, 0.22],
               [0.70, 0.66, 0.52], [0.55, 0.20, 0.12]];

var init = func {
    var desk = canvas.getDesktop();
    group = desk.createChild("group", "mga-wildlife-splats");
    group.hide();
    setprop("/sim/mga-wildlife/splats/count", 0);
};

var draw_one = func(it) {
    var c = COLOURS[it.colour];
    var k = light;
    var path = group.createChild("path");
    # Blob: an irregular 7-point outline. Coordinates in degrees; y grows downward on screen.
    var x = it.az;
    var y = -it.el;
    var n = 7;
    for (var i = 0; i < n; i += 1) {
        var a = 2 * math.pi * i / n;
        var rr = it.size * (0.7 + 0.6 * it.wobble[i]);
        var px = x + rr * math.cos(a);
        var py = y + rr * math.sin(a) * 0.8;
        if (i == 0) path.moveTo(px, py); else path.lineTo(px, py);
    }
    path.close();
    # Smear up the glass: a thin tapering triangle.
    path.moveTo(x - it.size * 0.45, y).lineTo(x + it.size * 0.45, y)
        .lineTo(x + it.drift, y - it.smear).close();
    path.setColorFill(c[0] * k, c[1] * k, c[2] * k, it.alpha);
    path.setStrokeLineWidth(0);
    it.path = path;
};

# n splats; big = a large insect (dragonfly).
var add = func(n, big = 0) {
    if (group == nil) return;
    for (var i = 0; i < n and size(items) < MAX; i += 1) {
        var w = [];
        for (var j = 0; j < 7; j += 1) append(w, r());
        var sz = big ? 0.6 + 0.4 * r() : 0.10 + 0.25 * r();
        var it = { az: WINDSHIELD.az[0] + (WINDSHIELD.az[1] - WINDSHIELD.az[0]) * r(),
                   el: WINDSHIELD.el[0] + (WINDSHIELD.el[1] - WINDSHIELD.el[0]) * r(),
                   size: sz, smear: sz * (1.5 + 4 * r()), drift: (r() - 0.5) * sz,
                   wobble: w, colour: int(r() * (big ? 3 : 5)), alpha: 0.55 + 0.3 * r() };
        draw_one(it);
        append(items, it);
    }
    setprop("/sim/mga-wildlife/splats/count", size(items));
};

var clean = func {
    var wow = getprop("/gear/gear[0]/wow") or getprop("/gear/gear[1]/wow") or getprop("/gear/gear[2]/wow");
    var gs = getprop("/velocities/groundspeed-kt") or 0;
    if (!wow or gs > 2) {
        gui.popupTip("Land and stop before cleaning the windshield", 3);
        return 0;
    }
    foreach (var it; items) it.path.del();
    items = [];
    setprop("/sim/mga-wildlife/splats/count", 0);
    gui.popupTip("Windshield cleaned", 2);
    return 1;
};

var relight = func {
    # The overlay is unlit 2D; scale the colours by the scene's light so splats aren't bright at night.
    var l = getprop("/rendering/scene/diffuse/red");
    if (l == nil) l = 1;
    l = 0.15 + 0.85 * l;
    if (math.abs(l - light) < 0.08) return;
    light = l;
    foreach (var it; items) {
        var c = COLOURS[it.colour];
        it.path.setColorFill(c[0] * l, c[1] * l, c[2] * l, it.alpha);
    }
};

var update = func(dt) {
    if (group == nil) return;
    var cockpit = getprop("/sim/current-view/internal") and (getprop("/sim/current-view/view-number") or 0) == 0;
    if (!cockpit or !size(items)) { group.hide(); return; }
    var W = getprop("/sim/startup/xsize") or 1024;
    var H = getprop("/sim/startup/ysize") or 768;
    var fov = getprop("/sim/current-view/field-of-view") or 55;
    var ppd = W / fov;
    var h = getprop("/sim/current-view/heading-offset-deg") or 0;   # positive = looking left
    var pch = getprop("/sim/current-view/pitch-offset-deg") or 0;   # positive = looking up
    if (h > 180) h -= 360;
    group.setTranslation(W / 2 + h * ppd, H / 2 + pch * ppd);
    group.setScale(ppd);
    group.show();
    t_light += dt;
    if (t_light > 2) { t_light = 0; relight(); }
};
