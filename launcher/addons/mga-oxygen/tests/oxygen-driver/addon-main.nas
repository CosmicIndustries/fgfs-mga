# mga-oxygen bench driver (test only): at 25,000 ft over the bench field, runs the oxygen scenario in sim time
# (speeded up) and prints "oxygen-driver: PASS/FAIL ..." lines, then "oxygen-driver: result N of M" and exits.
var out = func(t) { print("oxygen-driver: ", t); };
var n = 0; var bad = 0;
var ok = func(what, c, got="") { n += 1; if (!c) bad += 1; out((c ? "PASS " : "FAIL ") ~ what ~ (got == "" ? "" : " (" ~ got ~ ")")); };
var st = func(i, k) { return getprop("/sim/mga-oxygen/station[" ~ i ~ "]/" ~ k); };
var now = func getprop("/sim/time/elapsed-sec");
var steps = []; var k = 0; var t0 = 0; var seen = {}; var timer = nil;
# each step: [name, func returning 1 when done (or nil/0 to keep waiting), timeout in sim seconds]
var go = func {
    if (k >= size(steps)) {
        out(sprintf("result %d of %d passed", n - bad, n));
        timer.stop();
        var q = maketimer(3, func fgcommand("exit")); q.singleShot = 1; q.start();
        return;
    }
    var s = steps[k];
    var r = call(s[1], [], nil, nil, var err = []);
    if (size(err)) { ok(s[0] ~ " (error " ~ err[0] ~ ")", 0); k += 1; t0 = now(); return; }
    if (r) { k += 1; t0 = now(); return; }
    if (now() - t0 > s[2]) { ok(s[0] ~ " in " ~ s[2] ~ " s", 0); k += 1; t0 = now(); }
};
var sample = func(i) {            # blinker edges at station i
    var b = st(i, "blinker") ? 1 : 0;
    var key = "s" ~ i;
    if (!contains(seen, key)) seen[key] = {last: b, opens: 0};
    if (b and !seen[key].last) seen[key].opens += 1;
    seen[key].last = b;
};
var crew = func mgaOxygen.crew();
append(steps, ["fdm up", func getprop("/sim/signals/fdm-initialized") and now() > 5, 120]);
append(steps, ["add-on running on the B-17", func { ok("add-on running on the B-17", getprop("/sim/mga-oxygen/station[9]/name") == "Tail"); return 1; }, 10]);
append(steps, ["crew masks on at 25,000 ft, pilot's left to the player", func {
    if (!st(9, "mask")) return 0;
    ok("crew masks on at 25,000 ft", st(9, "mask") and st(1, "mask") and st(6, "mask"));
    ok("the pilot's mask is left to the player", !st(0, "mask"));
    ok("cabin altitude read from static pressure", math.abs(getprop("/sim/mga-oxygen/cabin-alt-ft") - 25000) < 1500, getprop("/sim/mga-oxygen/cabin-alt-ft"));
    mgaOxygen.mask(); return 1; }, 30]);
append(steps, ["blinkers breathe", func {
    sample(0); sample(9);
    if (now() - t0 < 30) return 0;
    ok("pilot's blinker opens and shuts with his breathing (about 7 in 30 s)", seen.s0.opens >= 4 and seen.s0.opens <= 10, seen.s0.opens);
    ok("tail's blinker too", seen.s9.opens >= 4 and seen.s9.opens <= 10, seen.s9.opens);
    return 1; }, 60]);
append(steps, ["oxygen check answered", func {
    if (!contains(seen, "asked")) { mgaOxygen.check(); seen.asked = 1; return 0; }
    if (now() - t0 < 40) return 0;
    ok("an oxygen check ran", getprop("/sim/mga-oxygen/checks") >= 1);
    ok("tail answered OK", st(9, "last-report") == "OK", st(9, "last-report"));
    return 1; }, 90]);
append(steps, ["tail's mask freezes, he passes out, blinker stops", func {
    if (!contains(seen, "froze")) { var c = crew(); c[9].ice = 1; c[9].next_squeeze = 1e6; seen.froze = 1; seen.s9.opens = 0; }
    sample(9);
    if (st(9, "state") != 2) return 0;
    ok("frozen mask: tail out within 8 min", now() - t0 < 480, int(now() - t0) ~ " s");
    ok("frozen mask: tail's blinker stopped", seen.s9.opens == 0, seen.s9.opens);
    return 1; }, 600]);
append(steps, ["missed check, someone sent, tail revived", func {
    if (!contains(seen, "asked2")) { mgaOxygen.check(); seen.asked2 = 1; seen.helper = nil; return 0; }
    var c = crew();
    if (seen.helper == nil) forindex (var i; c) if (c[i].task != nil) seen.helper = c[i].name;
    if (st(9, "state") != 0 or c[9].emerg > 0) return 0;
    ok("tail didn't answer and a crewman was sent back", seen.helper != nil, seen.helper);
    ok("tail revived by the emergency valve, then the valve shut", st(9, "state") == 0 and c[9].emerg == 0);
    ok("tail's mask cleared", c[9].ice < 0.1);
    return 1; }, 600]);
append(steps, ["helper back", func { var c = crew(); foreach (var m; c) if (m.away) return 0; ok("helper back on his station", 1); return 1; }, 300]);
append(steps, ["pilot takes his mask off, passes out, copilot revives him", func {
    if (!contains(seen, "off")) { mgaOxygen.mask(); seen.off = 1; seen.out = nil; return 0; }
    if (seen.out == nil and st(0, "state") == 2) seen.out = now() - t0;
    if (seen.out == nil or st(0, "state") != 0) return 0;
    ok("pilot without mask at 25,000 ft out in 3 to 7 min", seen.out >= 180 and seen.out <= 420, int(seen.out) ~ " s");
    ok("copilot put his mask on and revived him", st(0, "mask") and st(0, "emergency-turns") == 0);
    return 1; }, 900]);
append(steps, ["gas used and gauges", func {
    var p = []; for (var j = 0; j < 4; j += 1) append(p, getprop("/sim/mga-oxygen/system[" ~ j ~ "]/psi"));
    ok("every system below its 425 psi fill (use and cold)", p[0] < 425 and p[1] < 425 and p[2] < 425 and p[3] < 425,
       sprintf("%.0f %.0f %.0f %.0f", p[0], p[1], p[2], p[3]));
    ok("front left (2 men on 5 cylinders) holds the most pressure", p[0] > p[1] and p[0] > p[2] and p[0] > p[3], sprintf("%.0f %.0f %.0f %.0f", p[0], p[1], p[2], p[3]));
    fgcommand("screen-capture"); out("screenshot dir " ~ (getprop("/sim/paths/screenshot-dir") or "?"));
    return 1; }, 10]);
var flyOnly = func {
    steps = [steps[0], steps[1],
        ["two minutes of real flight", func {
            sample(1); sample(9);
            if (now() - t0 < 120) return 0;
            ok("copilot's and tail's blinkers move in flight", seen.s1.opens > 10 and seen.s9.opens > 10, seen.s1.opens ~ "/" ~ seen.s9.opens);
            ok("still in the air (above 10,000 ft)", getprop("/position/altitude-ft") > 10000, int(getprop("/position/altitude-ft")));
            out(sprintf("altitude after 2 min %d ft (started 25,000), boost %.2f, rpm %d", getprop("/position/altitude-ft"),
                getprop("/controls/engines/engine[0]/boost") or 0, getprop("/engines/engine[0]/rpm") or 0));
            return 1; }, 200]];
};
var main = func(addon) {
    if (getprop("/sim/mga-oxygen/driver/fly-only")) flyOnly();
    timer = maketimer(0.1, go);
    setlistener("/sim/signals/fdm-initialized", func(x) { if (x.getBoolValue() and !timer.isRunning) {
        var su = getprop("/sim/mga-oxygen/driver/speed-up"); if (su) setprop("/sim/speed-up", su);
        t0 = now(); timer.start(); } }, 1, 0);
    var fr = maketimer(10, func out(sprintf("frame rate %d, sim time %d s, pilot debt %.2f", getprop("/sim/frame-rate") or 0, now(), getprop("/sim/mga-oxygen/station[0]/debt") or 0)));
    fr.simulatedTime = 0; fr.start();
    out("loaded");
};
