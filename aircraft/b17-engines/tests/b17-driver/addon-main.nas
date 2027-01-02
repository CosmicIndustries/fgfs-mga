# B-17 engines bench driver (test only, fgfs-mga, GPL-2.0-or-later). Runs one scenario, chosen with
# --prop:/sim/b17-test/scenario=NAME, prints "b17-driver: PASS/FAIL ..." lines and "b17-driver: result N of M",
# then exits. Scenarios: start (on the ground, cold), perf25 (level speeds at 25,000 ft), climb (sea level to
# 20,000 ft), ceiling (climb rate at 35,000 ft), feather (feather and unfeather one engine at 10,000 ft),
# airstart (the in-air start at 25,000 ft that sank before), controls (cockpit levers and dial reach the engines).
var out = func(t) { print("b17-driver: ", t); };
var n = 0; var bad = 0;
var ok = func(what, c, got="") { n += 1; if (!c) bad += 1; out((c ? "PASS " : "FAIL ") ~ what ~ (got == "" ? "" : " (" ~ got ~ ")")); };
var num = func(p, d = 0) { var v = getprop(p); return v == nil ? d : v; };
var now = func num("/sim/time/elapsed-sec");
var trimTo = func(i, what, target) {   # a hand on the throttle: nudge it toward an rpm or a manifold pressure
    var v = what == "rpm" ? E(i, "rpm") : E(i, "mp-inhg");
    var th = num("/controls/engines/engine[" ~ i ~ "]/throttle");
    var g = what == "rpm" ? 0.00004 : 0.003;
    C(i, "throttle", math.max(0, math.min(1, th + math.max(-0.02, math.min(0.02, (target - v) * g)))));
};
var got = func(k) contains(seen, k) ? seen[k] : 0;
var E = func(i, k) num("/engines/engine[" ~ i ~ "]/" ~ k);
var C = func(i, k, v) setprop("/controls/engines/engine[" ~ i ~ "]/" ~ k, v);
var all = func(k, v) { for (var i = 0; i < 4; i += 1) C(i, k, v); };
var steps = []; var k = 0; var t0 = 0; var seen = {}; var timer = nil;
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
var S = func(name, f, tmax) append(steps, [name, f, tmax]);

# ---------------------------------------------------------------- a simple autopilot (elevator only)
# mode "alt": hold altitude; mode "ias": hold indicated airspeed with pitch (climb at set power).
var ap = {mode: "", alt: 0, ias: 0, pitchT: 0, integ: 0, on: 0};
var apTimer = maketimer(0, func {
    if (!ap.on) return;
    var dt = num("/sim/time/delta-sec"); if (dt <= 0) return;
    var pitch = num("/orientation/pitch-deg"); var q = num("/orientation/pitch-rate-degps");
    if (ap.mode == "alt") {
        var vsT = math.clamp(0.05 * (ap.alt - num("/position/altitude-ft")), -20, 20);
        ap.pitchT = math.clamp(ap.pitchT + dt * 0.04 * (vsT - num("/velocities/vertical-speed-fps")), -6, 12);
        var ias = num("/velocities/airspeed-kt");
        if (ias < 125) ap.pitchT -= dt * 0.1 * (125 - ias);        # never trade the last of the speed for height
    } else {
        ap.pitchT = math.clamp(ap.pitchT + dt * 0.02 * (num("/velocities/airspeed-kt") - ap.ias), -5, 15);
    }
    ap.integ = math.clamp(ap.integ - dt * 0.006 * (ap.pitchT - pitch), -1, 1);
    setprop("/controls/flight/elevator", math.clamp(ap.integ - 0.025 * (ap.pitchT - pitch) + 0.03 * q, -1, 1));
    # wings level with the ailerons, ball centred with the rudder
    setprop("/controls/flight/aileron", math.clamp(-0.03 * num("/orientation/roll-deg") - 0.02 * num("/orientation/roll-rate-degps"), -0.5, 0.5));
});
var apAlt = func(a) { ap.mode = "alt"; ap.alt = a; ap.on = 1; if (!apTimer.isRunning) { ap.pitchT = num("/orientation/pitch-deg"); ap.integ = num("/controls/flight/elevator"); apTimer.start(); } };
var apIas = func(v) { ap.mode = "ias"; ap.ias = v; ap.on = 1; if (!apTimer.isRunning) { ap.pitchT = num("/orientation/pitch-deg"); ap.integ = num("/controls/flight/elevator"); apTimer.start(); } };

var power = func(dial, rpm, thr = 1, mix = 1) {
    setprop("/controls/engines/mga-turbo-dial", dial);
    all("propeller-pitch", (rpm - 1150) / 1350); all("throttle", thr); all("mixture", mix);
};
var tas = func num("/velocities/airspeed-kt") * 0 + num("/instrumentation/airspeed-indicator/true-speed-kt", num("/velocities/equivalent-kt"));
var trueKt = func {   # true airspeed from the FDM's body velocities
    var u = num("/velocities/uBody-fps"); var v = num("/velocities/vBody-fps"); var w = num("/velocities/wBody-fps");
    return math.sqrt(u * u + v * v + w * w) * 0.592484;
};
var report = func(t) {
    out(sprintf("%s: alt %d ft, TAS %.0f kt, IAS %.0f kt, vs %.0f fpm, rpm %d/%d/%d/%d, MP %.1f in, fuel %.0f gph, elev %.2f, pitch %.1f",
        t, num("/position/altitude-ft"), trueKt(), num("/velocities/airspeed-kt"), num("/velocities/vertical-speed-fps") * 60,
        E(0, "rpm"), E(1, "rpm"), E(2, "rpm"), E(3, "rpm"), E(0, "mp-inhg"), E(0, "fuel-flow-gph"),
        num("/controls/flight/elevator"), num("/orientation/pitch-deg")));
};
var settle = func(label, secs, key) {   # wait secs of sim time, logging, then store TAS
    return func {
        if (ap.on and ap.mode == "alt" and !contains(seen, key ~ "at")) {    # first get to the altitude
            if (math.mod(int(now() - t0), 60) == 0 and !contains(seen, key ~ "g" ~ int(now() - t0))) { seen[key ~ "g" ~ int(now() - t0)] = 1; report(label ~ " (getting there)"); }
            if (math.abs(num("/position/altitude-ft") - ap.alt) > 150 or math.abs(num("/velocities/vertical-speed-fps")) > 3) return 0;
            seen[key ~ "at"] = 1; t0 = now(); out(sprintf("%s: at %d ft, measuring", label, ap.alt));
        }
        if (math.mod(int(now() - t0), 30) == 0 and !contains(seen, key ~ int(now() - t0))) { seen[key ~ int(now() - t0)] = 1; report(label); }
        if (now() - t0 < secs) return 0;
        seen[key] = trueKt(); report(label ~ " (settled)"); return 1;
    };
};

var fdmUp = func S("fdm up", func getprop("/sim/signals/fdm-initialized") and now() > 3
    and (getprop("/sim/presets/onground") or getprop("/sim/mga-airstart/engines-running") != nil), 120);
var engines = func S("engine system loaded", func { ok("engine system loaded", contains(globals, "mgaB17")); return 1; }, 10);

var scen = {};
scen.start = func {
    fdmUp(); engines();
    S("cold and dark", func {
        ok("engines stopped on the ground at the start", !getprop("/engines/engine[0]/running") and E(0, "rpm") < 10, E(0, "rpm"));
        return 1; }, 10);
    S("no start without prime and booster pump", func {
        if (!contains(seen, "dry")) {
            seen.dry = 1; setprop("/controls/electric/battery-switch", 1); C(0, "magnetos", 3); C(0, "mixture", 0);
            C(0, "throttle", 0.1); C(0, "fuel-pump", 0); C(0, "starter", 1);
        }
        var t = now() - t0;
        if (t > 30 and !contains(seen, "drymesh")) { seen.drymesh = 1; C(0, "starter", 0); C(0, "mga-mesh", 1); }
        if (t < 42) { if (E(0, "rpm") > got("dryrpm")) seen.dryrpm = E(0, "rpm"); return 0; }
        C(0, "mga-mesh", 0);
        ok("energize 30 s then mesh cranks the engine", got("dryrpm") > 40, int(got("dryrpm")) ~ " rpm peak");
        ok("but it doesn't fire with no primer and no booster pump", E(0, "rpm") < 100 and !(E(0, "rpm") > 300), int(E(0, "rpm")) ~ " rpm");
        return 1; }, 60);
    S("forgetting auto-rich: runs on the primer, then stops", func {
        if (!contains(seen, "p")) { seen.p = 1; C(0, "fuel-pump", 1); C(0, "starter", 1); }
        var t = now() - t0;
        C(0, "mga-primer", t > 24 and t < 28);
        if (t > 30 and !contains(seen, "pm")) { seen.pm = 1; C(0, "starter", 0); C(0, "mga-mesh", 1); }
        if (t > 30 and E(0, "rpm") > got("prpm")) seen.prpm = E(0, "rpm");
        if (t > 36) C(0, "mga-mesh", 0);
        if (t < 60) return 0;
        ok("fires on the primer charge", got("prpm") > 300, int(got("prpm")) ~ " rpm peak");
        ok("stops when the charge is burned with the mixture left in idle cut-off", E(0, "rpm") < 200, int(E(0, "rpm")) ~ " rpm");
        return 1; }, 90);
    S("copilot start: 1, 2, 3, 4 in the checklist's time", func {
        if (!contains(seen, "cs")) { seen.cs = 1; seen.cst = now(); mgaB17.copilotStart(); }
        var r = 0; for (var i = 0; i < 4; i += 1) if (getprop("/engines/engine[" ~ i ~ "]/running") and E(i, "rpm") > 500) r += 1;
        if (getprop("/sim/mga-b17/copilot") != "" or r < 4) return 0;
        var t = now() - seen.cst;
        ok("all four started by the copilot", r == 4, r);
        ok("the start took real time (30 s of energizing each, then the fire and the warm-up)", t > 120 and t < 420, int(t) ~ " s");
        ok("mixtures in AUTO-RICH after the start", getprop("/sim/mga-b17/engine[3]/mixture-position") == "AUTO-RICH");
        return 1; }, 420);
    S("warm up at the cracked throttle", func {
        if (now() - t0 < 20) return 0;
        report("idle");
        ok("idle about 800 to 1,300 rpm at the cracked throttle", E(1, "rpm") > 700 and E(1, "rpm") < 1400, int(E(1, "rpm")));
        return 1; }, 30);
    S("run-up: 1,500 rpm, props exercised (300 to 400 rpm drop at full low rpm)", func {
        if (!contains(seen, "ru")) { seen.ru = 1; setprop("/controls/gear/brake-parking", 1); }
        var t = now() - t0;
        if (t < 25) { trimTo(1, "rpm", 1500); return 0; }          # the crew sets 1,500 rpm with the throttle
        if (!contains(seen, "r15")) { seen.r15 = E(1, "rpm"); C(1, "propeller-pitch", 0); }
        if (t < 40) return 0;
        var drop = seen.r15 - E(1, "rpm");
        out(sprintf("run-up: %d rpm, props back: %d rpm", seen.r15, E(1, "rpm")));
        ok("prop exercise drop 250 to 450 rpm (checklist: 300 to 400)", drop > 250 and drop < 450, int(drop) ~ " rpm");
        C(1, "propeller-pitch", 1);
        return 1; }, 60);
    S("magneto check at 28 in: single magneto drops rpm a little", func {
        var t = now() - t0;
        if (t < 25) { trimTo(0, "mp", 28); return 0; }
        if (!contains(seen, "mb")) { seen.mb = E(0, "rpm"); seen.mmp = E(0, "mp-inhg"); C(0, "magnetos", 1); }
        if (t < 32) return 0;
        var d = seen.mb - E(0, "rpm"); C(0, "magnetos", 3);
        out(sprintf("mag check: %.1f in, %d rpm both, drop %d on L", seen.mmp, seen.mb, d));
        ok("28 in on the ground is below the governor (a mag drop can show)", seen.mb < 2450, int(seen.mb) ~ " rpm");
        ok("left magneto alone drops rpm (10 to 150; limit 100)", d >= 10 and d < 150, int(d));
        return 1; }, 45);
    S("takeoff power static: dial 8, full throttle: 46 in, 2,500 rpm", func {
        if (!contains(seen, "to")) { seen.to = 1; power(8, 2500); }
        if (now() - t0 < 15) return 0;
        report("takeoff power, brakes on");
        ok("46 in at dial 8 and full throttle (SOP 45, redline 46)", math.abs(E(0, "mp-inhg") - 46) < 1.5, sprintf("%.1f", E(0, "mp-inhg")));
        ok("2,500 rpm on the governor", math.abs(E(0, "rpm") - 2500) < 80, int(E(0, "rpm")));
        return 1; }, 30);
    S("turbos off", func {
        if (!contains(seen, "tf")) { seen.tf = 1; setprop("/controls/engines/mga-turbo-dial", 0); }
        if (now() - t0 < 10) return 0;
        ok("dial 0 at full throttle holds ambient manifold pressure", E(0, "mp-inhg") < 31, sprintf("%.1f", E(0, "mp-inhg")));
        all("throttle", 0.1);
        return 1; }, 20);
    S("copilot shutdown", func {
        if (!contains(seen, "sd")) { seen.sd = 1; mgaB17.copilotStop(); }
        if (getprop("/sim/mga-b17/copilot") != "") return 0;
        var r = 0; for (var i = 0; i < 4; i += 1) if (E(i, "rpm") > 50) r += 1;
        ok("all four stopped by idle cut-off", r == 0, r);
        return 1; }, 200);
};

scen.perf25 = func {
    fdmUp(); engines();
    S("military power at 25,000 ft", func {
        power(8, 2500); apAlt(25000); return 1; }, 5);
    S("settle", settle("military 2500/46", 360, "mil"), 1500);
    S("287 mph at 25,000 ft", func {
        ok("military power, 25,000 ft: TAS 249 kt (287 mph) within 5%", math.abs(seen.mil - 249) < 12.5, sprintf("%.0f kt", seen.mil));
        ok("MP 46 in held at 25,000 ft", math.abs(E(0, "mp-inhg") - 46) < 1.5, sprintf("%.1f", E(0, "mp-inhg")));
        ok("altitude held (autopilot)", math.abs(num("/position/altitude-ft") - 25000) < 300, int(num("/position/altitude-ft")));
        power(5.76, 2300); return 1; }, 5);
    S("settle", settle("max continuous 2300/41.5", 360, "mc"), 1500);
    S("263 mph at 25,000 ft", func {
        ok("max continuous (2,300 rpm, 41.5 in), 25,000 ft: TAS 228.5 kt (263 mph) within 6%", math.abs(seen.mc - 228.5) < 14, sprintf("%.0f kt", seen.mc));
        ok("MP about 41.5 in", math.abs(E(0, "mp-inhg") - 41.5) < 1.5, sprintf("%.1f", E(0, "mp-inhg")));
        return 1; }, 5);
};

scen.climb = func {
    fdmUp(); engines();
    S("climb from 1,000 ft at 2,300 rpm and 41.5 in, 135 mph IAS", func {
        power(5.76, 2300); apIas(117); seen.c0 = now(); return 1; }, 5);
    S("to 20,000 ft", func {
        if (math.mod(int(now() - t0), 120) == 0 and !contains(seen, "c" ~ int(now() - t0))) { seen["c" ~ int(now() - t0)] = 1; report("climb"); }
        if (num("/position/altitude-ft") < 20000) return 0;
        var m = (now() - seen.c0) / 60;
        report("20,000 ft");
        ok("sea level to 20,000 ft in 37 min +-25% (Sally B / AAF figure; weight not given)", m > 27.75 and m < 46.25, sprintf("%.1f min", m));
        return 1; }, 4200);
};

scen.ceiling = func {   # the IAS hold rides a phugoid up there, so measure the climb as energy: h + V^2/2g
    fdmUp(); engines();
    S("military power climb at 35,000 ft", func { power(8, 2500); apIas(110); return 1; }, 5);
    var energy = func { var v = trueKt() / 0.592484; return num("/position/altitude-ft") + v * v / (2 * 32.174); };
    S("climb at military power, best rate", func {
        var t = now() - t0;
        if (math.mod(int(t), 30) == 0 and !contains(seen, "c" ~ int(t))) { seen["c" ~ int(t)] = 1; report("ceiling climb"); }
        if (t >= 120 and !contains(seen, "e0")) { seen.e0 = energy(); seen.h0 = num("/position/altitude-ft"); seen.te = now(); }
        if (t < 360) return 0;
        var dt = (now() - seen.te) / 60;
        var h1 = num("/position/altitude-ft");
        seen.roc = (energy() - seen.e0) / dt; seen.hm = (seen.h0 + h1) / 2;
        out(sprintf("energy climb over %.1f min: %.0f fpm at a mean %d ft", dt, seen.roc, seen.hm));
        return 1; }, 420);
    S("service ceiling 35,600 ft", func {
        ok("climbing 50 to 500 fpm near 34,000 ft (service ceiling 35,600 ft = 100 fpm)", seen.roc > 50 and seen.roc < 500,
            sprintf("%.0f fpm at %d ft", seen.roc, seen.hm));
        return 1; }, 5);
};

scen.feather = func {
    fdmUp(); engines();
    S("cruise at 10,000 ft", func { power(5, 2100); apAlt(10000); return 1; }, 5);
    S("settle", settle("cruise", 90, "cr"), 120);
    S("feather engine 1", func {
        if (!contains(seen, "fb")) {
            seen.fb = 1; C(0, "throttle", 0); C(0, "mixture", 0);
            C(0, "mga-feather-button", 1);
            var t = maketimer(0.3, func C(0, "mga-feather-button", 0)); t.singleShot = 1; t.start();
        }
        if (num("/sim/mga-b17/engine[0]/blade-feather-norm") < 1) return 0;
        seen.ft = now() - t0;
        return 1; }, 40);
    S("feathered", func {
        if (now() - t0 < 45) return 0;
        report("engine 1 feathered");
        ok("blades feathered in about 10 s", seen.ft > 7 and seen.ft < 14, sprintf("%.1f s", seen.ft));
        ok("feathered propeller winds down (under 100 rpm 45 s after full feather)", E(0, "rpm") < 100, int(E(0, "rpm")));
        ok("the other three keep running", E(1, "rpm") > 1900 and E(3, "rpm") > 1900, int(E(3, "rpm")));
        return 1; }, 70);
    S("unfeather: hold the button to 800 rpm", func {
        if (!contains(seen, "uf")) { seen.uf = 1; C(0, "mixture", 1); C(0, "throttle", 0.2); C(0, "mga-unfeather-hold", 1); }
        if (E(0, "rpm") < 800) return 0;
        C(0, "mga-unfeather-hold", 0); seen.ut = now() - t0;
        out(sprintf("800 rpm after %.1f s of holding", seen.ut));
        return 1; }, 40);
    S("engine 1 back", func {
        if (now() - t0 > 15) C(0, "throttle", 1);                   # warmed a moment, then back to cruise power
        if (now() - t0 < 45) return 0;
        report("engine 1 unfeathered");
        ok("unfeathered and windmilled up to 800 rpm", seen.ut < 30, sprintf("%.1f s", seen.ut));
        ok("engine 1 running again on the governor", E(0, "rpm") > 1800, int(E(0, "rpm")));
        return 1; }, 70);
};

scen.airstart = func {
    fdmUp(); engines();
    S("two minutes at 25,000 ft as the oxygen check starts (no autopilot)", func {
        if (!contains(seen, "a0")) { seen.a0 = num("/position/altitude-ft"); }
        var s = int((now() - t0) / 10);
        if (!contains(seen, "r" ~ s)) { seen["r" ~ s] = 1; report(sprintf("t+%d s", now() - t0)); }
        if (now() - t0 < 120) return 0;
        report("after 2 min");
        var d = num("/position/altitude-ft") - seen.a0;
        ok("no big sink: within 1,500 ft of the start after 2 min (was about -5,000)", d > -1500, sprintf("%+d ft", d));
        ok("engines running", E(0, "rpm") > 1800 and E(3, "rpm") > 1800, int(E(0, "rpm")));
        return 1; }, 200);
};

scen.controls = func {
    fdmUp(); engines();
    S("cockpit levers move the engine inputs", func {
        setprop("/controls/electric/battery-switch", 1);
        C(2, "propeller-pitch", 0); C(2, "mixture", 0.5); setprop("/controls/engines/mga-turbo-dial", 8);
        return 1; }, 5);
    S("read back", func {
        if (now() - t0 < 2) return 0;
        ok("propeller lever at the back: governor 1,150 rpm", math.abs(num("/sim/mga-b17/engine[2]/governor-rpm") - 1150) < 1);
        ok("mixture lever in the middle: AUTO-LEAN", getprop("/sim/mga-b17/engine[2]/mixture-position") == "AUTO-LEAN");
        ok("dial 8: waste gate limit 46 in", math.abs(num("/sim/mga-b17/engine[2]/turbo-target-inhg") - 46) < 0.01);
        setprop("/controls/electric/battery-switch", 0); setprop("/controls/engines/mga-turbo-dial", 3);
        return 1; }, 5);
    S("no power: waste gates hold", func {
        if (now() - t0 < 2) return 0;
        ok("without electrical power the waste gate stays where it was", math.abs(num("/fdm/yasim/mga-b17/engine[2]/wastegate") - 0.92) < 0.001,
           sprintf("%.3f", num("/fdm/yasim/mga-b17/engine[2]/wastegate")));
        fgcommand("screen-capture");
        return 1; }, 5);
};

scen.crank = func {   # one engine: energize 30 s, mesh, every second of sim time
    fdmUp(); engines();
    S("crank engine 1", func {
        var t = now() - t0;
        if (!contains(seen, "c")) { seen.c = 1; setprop("/controls/electric/battery-switch", 1); C(0, "magnetos", 3);
            C(0, "fuel-pump", 1); C(0, "throttle", 0.1); C(0, "mixture", 0); C(0, "starter", 1); }
        C(0, "mga-primer", t > 30 and E(0, "rpm") > 40);
        if (t > 30 and !contains(seen, "m")) { seen.m = 1; C(0, "mga-mesh", 1); }
        if (math.mod(int(t), 2) == 0 and !contains(seen, "p" ~ int(t))) { seen["p" ~ int(t)] = 1;
            out(sprintf("crank t %d: volts %.1f, flywheel %.2f, starter out %d, cranking %d, rpm %.0f, mags out %d, mix out %.3f, prime %.2f, running %d",
                t, num("/systems/electrical/volts"), num("/sim/mga-b17/engine[0]/flywheel-norm"), num("/fdm/yasim/mga-b17/engine[0]/starter"),
                getprop("/engines/engine[0]/cranking") ? 1 : 0, E(0, "rpm"), num("/fdm/yasim/mga-b17/engine[0]/magnetos"),
                num("/fdm/yasim/mga-b17/engine[0]/mixture"), num("/sim/mga-b17/engine[0]/prime-norm"), getprop("/engines/engine[0]/running") ? 1 : 0)); }
        if (int(t) == 36 and !contains(seen, "dump")) { seen.dump = 1;
            foreach (var n; props.globals.getNode("/engines/engine[0]").getChildren()) if (n.getValue() != nil) out("dump engine0 " ~ n.getName() ~ " = " ~ n.getValue());
            foreach (var n; props.globals.getNode("/fdm/yasim/mga-b17/engine[0]").getChildren()) if (n.getValue() != nil) out("dump fdm0 " ~ n.getName() ~ " = " ~ n.getValue() ~ " " ~ n.getType());
            foreach (var n; props.globals.getNode("/controls/engines/engine[0]").getChildren()) if (n.getValue() != nil) out("dump ctl0 " ~ n.getName() ~ " = " ~ n.getValue());
            foreach (var k; ["/sim/crashed", "/sim/freeze/master", "/sim/freeze/clock", "/position/altitude-agl-ft", "/sim/speed-up", "/sim/time/elapsed-sec", "/fdm/yasim/frame-rate", "/consumables/fuel/tank[0]/level-lbs", "/engines/engine[0]/out-of-fuel"]) out("dump " ~ k ~ " = " ~ (getprop(k) == nil ? "nil" : getprop(k))); }
        if (t > 30 and E(0, "rpm") > 300) { C(0, "mixture", 1); C(0, "mga-mesh", 0); C(0, "starter", 0); C(0, "mga-primer", 0); }
        return t > 60; }, 90);
};

scen.look = func {   # cockpit shots of the pedestal for a person to look at (bench run with drawing on)
    fdmUp(); engines();
    var shots = [[-25, -45], [-12, -38], [-35, -55], [-38, -48]];
    S("look at the pedestal", func {
        var t = now() - t0;
        var k = int(t / 6);
        if (k >= size(shots)) return 1;
        if (!contains(seen, "v" ~ k)) { seen["v" ~ k] = 1;
            if (k == 0 and contains(globals, "mgaOxygen")) globals.mgaOxygen.toggle();   # its panel opens over the view
            setprop("/sim/current-view/view-number", 0);
            setprop("/sim/current-view/heading-offset-deg", shots[k][0]);
            setprop("/sim/current-view/pitch-offset-deg", shots[k][1]);
            setprop("/sim/current-view/field-of-view", 60);
            if (k == 1) { all("throttle", 0.5); C(1, "propeller-pitch", 0.2); C(2, "mixture", 0.4); setprop("/controls/engines/mga-turbo-dial", 8); }
        }
        if (math.mod(t, 6) > 4 and !contains(seen, "s" ~ k)) { seen["s" ~ k] = 1; setprop("/sim/paths/screenshot-dir", getprop("/sim/fg-home") ~ "/Export/bench"); fgcommand("screen-capture"); out("look: shot " ~ k); }
        return 0; }, 40);
};

scen.probe = func {   # the first seconds of a flight, every 0.5 s of sim time from the add-on's load
    var pt = maketimer(0.5, func {
        out(sprintf("probe t %.1f: rpm %d, TAS %.0f kt, alt %d, mags %d, mix %.2f, adv %.2f, fdm %d, torque %.0f, feather %d, running %d",
            now(), E(0, "rpm"), trueKt(), num("/position/altitude-ft"), num("/fdm/yasim/mga-b17/engine[0]/magnetos"),
            num("/fdm/yasim/mga-b17/engine[0]/mixture"), num("/fdm/yasim/mga-b17/engine[0]/advance"),
            getprop("/sim/signals/fdm-initialized") ? 1 : 0, E(0, "torque-ftlb"), num("/fdm/yasim/mga-b17/engine[0]/feather"), getprop("/engines/engine[0]/running") ? 1 : 0));
        if (now() > 40) fgcommand("exit");
    });
    pt.simulatedTime = 1; pt.start();
};

var main = func(addon) {
    var sc = getprop("/sim/b17-test/scenario") or "start";
    if (!contains(scen, sc)) { out("no scenario " ~ sc); return; }
    scen[sc]();
    if (sc == "probe") return;
    timer = maketimer(0.1, go);
    setlistener("/sim/signals/fdm-initialized", func(x) { if (x.getBoolValue() and !timer.isRunning) {
        var su = getprop("/sim/b17-test/speed-up"); if (su) setprop("/sim/speed-up", su);
        t0 = now(); timer.start(); } }, 1, 0);
    out("loaded, scenario " ~ sc);
};
