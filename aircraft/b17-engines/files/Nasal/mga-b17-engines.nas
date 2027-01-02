# B-17G engines for FGAddon's B-17 (fgfs-mga b17-engines, GPL-2.0-or-later).
#
# The YASim file (Systems/b17-yasim.xml) reads its engine inputs from /fdm/yasim/mga-b17/engine[n]; this file
# writes them every frame from the cockpit controls, so the controls behave as the B-17G's did:
#
#   mixture lever   /controls/engines/engine[n]/mixture        IDLE CUT-OFF (0), AUTO-LEAN (0.5), AUTO-RICH (1):
#                   an automatic carburettor, so the fuel follows the air (auto-lean 1.15 and auto-rich 1.40 times
#                   YASim's ideal, the fuel flows of the 486th BG cruise table). No fuel without fuel pressure:
#                   the booster pump, or the engine pump once the engine turns over 400 rpm.
#   propeller lever /controls/engines/engine[n]/propeller-pitch governor, 1,150 (0) to 2,500 rpm (1)
#   feathering      /controls/engines/engine[n]/mga-feather-button   press: the pump drives the blades to full feather
#                   in about 10 s and the button pops out; press again while it runs to stop it. Hold it (or the
#                   Engines window's "Unfeather (hold)") with the blades feathered to unfeather; let go at 800 rpm.
#   turbo dial      /controls/engines/mga-turbo-dial (0 to 10)  the B-17G's electronic boost selector: 8 is takeoff,
#                   46 in; 9 and 10 are the emergency range (about 48 and 50 in). 0 is waste gates open. With no
#                   electrical power the waste gates hold where they were.
#   inertia starter /controls/engines/engine[n]/starter (START, FlightGear's s key) spins the flywheel up (about
#                   30 s); /controls/engines/engine[n]/mga-mesh (MESH) engages it; with START held
#                   too (the 303rd BG SOP) it cranks as long as both are held, MESH alone for a few seconds.
#   primer          /controls/engines/engine[n]/mga-primer (hold, with the booster pump on) gives the fuel charge
#                   the engine fires on with the mixture still in IDLE CUT-OFF; move the mixture to AUTO-RICH when
#                   it fires, or it stops when the charge is burned.
#   magnetos        /controls/engines/engine[n]/magnetos as usual; at cranking speed the spark needs the booster
#                   coil, which only works while MESH is on (below 150 rpm).
#
# The copilot can run the start and the shutdown (the } key or the Engines window): the checklist's steps at the
# checklist's pace, engine 1, 2, 3, 4. Nothing here starts an engine faster than the real sequence.
# Sources and the estimates are listed in fgfs-mga's aircraft/b17-engines/README.md.

var N = 4;
var FDM = "/fdm/yasim/mga-b17/engine[%d]";
var ST = "/sim/mga-b17/engine[%d]";
var INHG = 3386.389;
var WG_REF = 50;        # wastegate-mp in the YASim file
var TURBO = 4.2;        # turbo-mul in the YASim file
var PROP_MIN = 20;      # min-rpm in the YASim file (engine shaft: the reduction is folded into the propeller)
var PROP_MAX = 2500;    # max-rpm
var GOV_LOW = 1150;     # governor range, engine rpm
var GOV_HIGH = 2500;
var R_LEAN = 1.15;      # fuel per unit of YASim's ideal fuel (see the README)
var R_RICH = 1.40;
var R_PRIME = 1.20;
var FEATHER_S = 10;     # estimate: the README says why
var UNFEATHER_S = 8;    # estimate
var VOLTS_MIN = 18;

# YASim's reference charge density for this engine (PistonEngine::setTurboParams)
var P0 = 101325;
var Pref = math.min(P0 * TURBO, WG_REF * INHG);
var RHO0 = Pref / (287.1 * 288.15 * math.pow(Pref / P0, 2 / 7));

var clamp = func(v, a, b) { return v < a ? a : (v > b ? b : v); };
var num = func(p, d = 0) { var v = getprop(p); return v == nil ? d : v; };
var volts = func num("/systems/electrical/volts");
var powered = func volts() > VOLTS_MIN;

var say = func(t) { print("mga-b17: ", t); setprop("/sim/mga-b17/last-message", t); };
var tip = func(t) { say(t); call(func gui.popupTip(t), [], nil, nil, var e = []); };

# ---------------------------------------------------------------- state per engine
var eng = [];
for (var i = 0; i < N; i += 1) {
    var c = "/controls/engines/engine[" ~ i ~ "]";
    props.globals.initNode(c ~ "/mga-mesh", 0, "BOOL");
    props.globals.initNode(c ~ "/mga-primer", 0, "BOOL");
    props.globals.initNode(c ~ "/mga-feather-button", 0, "BOOL");
    props.globals.initNode(c ~ "/mga-unfeather-hold", 0, "BOOL");
    props.globals.initNode(c ~ "/fuel-pump", 0, "BOOL");
    props.globals.initNode(c ~ "/propeller-pitch", 1, "DOUBLE");
    var f = sprintf(FDM, i);
    foreach (var k; ["advance", "mixture", "boost", "wastegate"])
        props.globals.initNode(f ~ "/" ~ k, 0, "DOUBLE");
    props.globals.initNode(f ~ "/advance", 1, "DOUBLE");
    props.globals.initNode(f ~ "/feather", 0, "INT");
    props.globals.initNode(f ~ "/starter", 0, "BOOL");
    props.globals.initNode(f ~ "/magnetos", 0, "INT");
    append(eng, {
        c: props.globals.getNode(c, 1), f: props.globals.getNode(f, 1),
        s: props.globals.getNode(sprintf(ST, i), 1), e: props.globals.getNode("/engines/engine[" ~ i ~ "]", 1),
        flywheel: 0, prime: 0, blade: 0, feathering: 0, unfeathering: 0, lastBtn: 0, wg: 0, boost: 0,
    });
}
props.globals.initNode("/controls/engines/mga-turbo-dial", 0, "DOUBLE");

var carbName = func(m) { return m < 0.15 ? "IDLE CUT-OFF" : (m < 0.65 ? "AUTO-LEAN" : "AUTO-RICH"); };

# In-air start guard. YASim starts every engine at 0.01 rad/s, even in the air (PropEngine::init), and its
# windmill torque grows as 1/rpm, so at 150 kt the first frame flings the propellers to tens of thousands of
# rpm; their thrust then throws the aircraft to 1,000 kt (the stock B-17 does it too: 20,800 rpm and 400 kt a
# second after a 25,000 ft start on the cloud bench). Until every engine is back under 2,700 rpm the guard
# asks YASim for zero propeller thrust (PROPFEATHER); the governor pulls the rpm down. It only runs at an in-air start, for the
# first seconds; a pilot never meets it.
var guard = {on: 0, t: 0, peak: 0};

# ---------------------------------------------------------------- one engine, one frame
var step = func(i, dt) {
    var E = eng[i]; var c = E.c; var f = E.f; var s = E.s;
    var rpm = num(E.e.getPath() ~ "/rpm");
    var pw = powered();

    # inertia starter: START energizes the flywheel, MESH engages it
    var start = c.getValue("starter") ? 1 : 0;
    var mesh = c.getValue("mga-mesh") ? 1 : 0;
    # The 303rd BG engine SOP: "Hold the start switch on as you push the mesh switch on", so the motor keeps
    # driving the flywheel while it cranks and the engine turns over for as long as both are held. MESH alone
    # cranks on the flywheel's stored energy for a few seconds (an estimate).
    if (start and pw) E.flywheel += (1 - E.flywheel) * dt / 10;      # about 95% in 30 s
    else E.flywheel -= E.flywheel * dt / 60;                        # coasts down
    var cranking = 0;
    if (mesh and pw and E.flywheel > 0.1) {
        cranking = 1;
        E.flywheel -= E.flywheel * dt / 2.0;                        # with START held it settles near 0.17
    }
    f.setBoolValue("starter", cranking);

    # ignition: at cranking speed (under 150 rpm, a guess) the spark comes from the booster coil, live only with MESH on
    var mags = int(num(c.getPath() ~ "/magnetos"));
    f.setIntValue("magnetos", (rpm > 150 or (mesh and pw)) ? mags : 0);

    # fuel pressure: booster pump (electric) or the engine-driven pump
    var boosterOn = c.getValue("fuel-pump") and pw;
    var pressure = boosterOn or rpm > 400;

    # primer: needs booster pump pressure; the charge burns as the engine turns
    if (c.getValue("mga-primer") and boosterOn) E.prime = math.min(E.prime + dt / 2, 1.5);   # pumped hard
    if (rpm > 40) E.prime = math.max(E.prime - dt * rpm / 1000, 0);  # a held primer keeps it running to ~500 rpm

    # carburettor
    var lever = num(c.getPath() ~ "/mixture");
    var r = 0;
    if (lever >= 0.65) r = R_RICH; elsif (lever >= 0.15) r = R_LEAN;
    if (!pressure) r = 0;
    if (r == 0 and E.prime > 0) r = R_PRIME;
    var mp = num(E.e.getPath() ~ "/mp-inhg", num("/environment/pressure-inhg", 29.92)) * INHG;
    var p = math.max(num("/environment/pressure-inhg", 29.92) * INHG, 1000);
    var T = num("/environment/temperature-degc", 15) + 273.15;
    var rho = mp / (287.1 * T * math.pow(math.max(mp / p, 0.01), 2 / 7));
    f.setDoubleValue("mixture", clamp(r * (rho / RHO0) / 1.5125, 0, 1));

    # turbo regulator (B-17G electronic boost control): one dial, one regulator per engine
    var d = clamp(num("/controls/engines/mga-turbo-dial"), 0, 10);
    var target = d <= 8 ? 29.92 + (46 - 29.92) * d / 8 : 46 + 2 * (d - 8);
    if (pw) { E.wg = target / WG_REF; E.boost = d > 0.05 ? 1 : 0; }   # no power: waste gates stay put
    f.setDoubleValue("wastegate", E.wg);
    f.setDoubleValue("boost", E.boost);
    s.setDoubleValue("turbo-target-inhg", target);

    # feathering (Hamilton Standard Hydromatic, electric feathering pump)
    var btn = c.getValue("mga-feather-button") ? 1 : 0;
    var hold = btn or c.getValue("mga-unfeather-hold");
    if (btn and !E.lastBtn) {
        if (E.feathering) { E.feathering = 0; tip(sprintf("Engine %d feathering stopped (button pulled out)", i + 1)); }
        elsif (E.blade < 1) { E.feathering = 1; tip(sprintf("Engine %d feathering", i + 1)); }
    }
    E.lastBtn = btn;
    if (E.feathering and pw) {
        E.blade = math.min(E.blade + dt / FEATHER_S, 1);
        if (E.blade >= 1) { E.feathering = 0; tip(sprintf("Engine %d feathered; the button popped out", i + 1)); }
    } elsif (E.blade >= 1 and hold and pw) {
        E.unfeathering = 1;
    }
    if (E.unfeathering) {
        if (hold and pw) E.blade = math.max(E.blade - dt / UNFEATHER_S, 0);
        else {
            E.unfeathering = 0;
            if (E.blade > 0.9) E.blade = 1;
            else tip(sprintf("Engine %d unfeathered at %d rpm; the governor has it", i + 1, rpm));
        }
    }
    if (!E.feathering and !E.unfeathering and E.blade < 1)
        E.blade = math.max(E.blade - dt / 3, 0);                   # the governor takes the blades back
    s.setDoubleValue("blade-feather-norm", E.blade);
    s.setBoolValue("feathering-pump", (E.feathering or E.unfeathering) and pw);
    f.setIntValue("feather", (E.blade > 0.95 or guard.on) ? 1 : 0);

    # governor
    var L = clamp(num(c.getPath() ~ "/propeller-pitch", 1), 0, 1);
    var govRpm = GOV_LOW + L * (GOV_HIGH - GOV_LOW);
    var adv = clamp((govRpm - PROP_MIN) / (PROP_MAX - PROP_MIN), 0, 1);
    # YASim's governor seeks a torque that scales with the engine's own. With the engine dead (friction torque
    # below zero: stopped, cut, or windmilling) it works backwards, coarsening when the rpm is low and fining when
    # it is high, so a dead engine would end on the coarse stop and stop (and could never windmill back to a
    # restart). So with a dead engine the Nasal puts YASim's setting on the far side of what the real governor
    # would seek: a windmilling engine holds its set rpm as the real one does, the in-air start spike is pulled
    # down, and feathering and unfeathering move the blades the way the pump does.
    var dead = num(E.e.getPath() ~ "/torque-ftlb") < 0;
    var a = adv * (1 - E.blade);
    if (E.unfeathering) a = dead ? 0 : 1;                           # blades to fine
    elsif (E.feathering or E.blade >= 1) a = dead ? 1 : 0;          # blades to coarse
    elsif (dead) a = rpm < govRpm ? 0 : 1;                          # seek the set rpm the real way
    f.setDoubleValue("advance", a);

    s.setDoubleValue("flywheel-norm", E.flywheel);
    s.setDoubleValue("prime-norm", math.min(E.prime, 1));
    s.setValue("mixture-position", carbName(lever));
    s.setDoubleValue("governor-rpm", govRpm);
    s.setBoolValue("fuel-pressure", pressure);
};

var pumps = 0;
var loop = maketimer(0, func {
    var dt = num("/sim/time/delta-sec", 0);
    if (dt <= 0) return;
    if (guard.on) {
        guard.t += dt;
        var hi = 0;
        for (var i = 0; i < N; i += 1) hi = math.max(hi, num("/engines/engine[" ~ i ~ "]/rpm"));
        guard.peak = math.max(guard.peak, hi);
        if ((guard.t > 0.5 and hi < 2700) or guard.t > 30) {
            guard.on = 0;
            say(sprintf("in-air start guard: propellers held at zero thrust for %.1f s while YASim's start-up windmill spike (%d rpm) died down", guard.t, guard.peak));
        }
    }
    var n = 0;
    for (var i = 0; i < N; i += 1) { step(i, dt); if (eng[i].feathering or eng[i].unfeathering) n += 1; }
    if (n > 1 and pumps <= 1) tip("Two feathering pumps at once: one at a time, except in an emergency (battery load)");
    pumps = n;
});

# ---------------------------------------------------------------- the copilot's start and shutdown
var seq = nil; var seqT = 0; var seqSteps = []; var seqK = 0;
var seqRun = func(name, steps) {
    if (seq != nil) seq.stop();
    seqSteps = steps; seqK = 0; seqT = 0;
    setprop("/sim/mga-b17/copilot", name);
    seq = maketimer(0.1, func {
        var dt = 0.1 * num("/sim/speed-up", 1);
        seqT += dt;
        if (seqK >= size(seqSteps)) { seq.stop(); seq = nil; setprop("/sim/mga-b17/copilot", ""); return; }
        var r = seqSteps[seqK](seqT);
        if (r) { seqK += 1; seqT = 0; }
    });
    seq.start();
};
var C = func(i, k, v) { setprop("/controls/engines/engine[" ~ i ~ "]/" ~ k, v); };

var seqFailed = [];
var startSteps = func {
    var st = [];
    seqFailed = [];
    append(st, func(t) {
        say("copilot: starting engines (cowl flaps open, turbos off, idle cut-off, throttles cracked, props high rpm)");
        setprop("/controls/electric/battery-switch", 1);
        setprop("/controls/engines/mga-turbo-dial", 0);
        for (var i = 0; i < N; i += 1) {
            C(i, "cowl-flaps-cmd", 4); C(i, "mixture", 0); C(i, "throttle", 0.1);
            C(i, "propeller-pitch", 1); C(i, "magnetos", 3); C(i, "fuel-pump", 1);
        }
        return 1;
    });
    foreach (var i; [0, 1, 2, 3]) {
        (func(i) {
            var tries = 0;
            append(st, func(t) {                         # "start one": energize, prime slowly
                if (eng[i].e.getValue("running") and num(eng[i].e.getPath() ~ "/rpm") > 400) return 1;
                if (t < 0.2) say(sprintf("copilot: start %d, energizing", i + 1));
                C(i, "starter", 1);
                return t >= 30;
            });
            append(st, func(t) {                         # "mesh one": mesh, prime in strokes until it fires
                if (eng[i].e.getValue("running") and num(eng[i].e.getPath() ~ "/rpm") > 300 and t > 0.5) {   # it fires: auto-rich
                    C(i, "mga-mesh", 0); C(i, "starter", 0); C(i, "mga-primer", 0); C(i, "mixture", 1);
                    say(sprintf("copilot: %d running, mixture auto-rich", i + 1));
                    return 1;
                }
                C(i, "mga-mesh", 1);                     # START stays held (303rd BG SOP)
                C(i, "mga-primer", num(eng[i].e.getPath() ~ "/rpm") > 40);   # prime once it turns over, not before
                if (t > 15) {
                    C(i, "mga-mesh", 0); C(i, "starter", 0); C(i, "mga-primer", 0); C(i, "mixture", 0);
                    tries += 1;
                    if (tries >= 2) { append(seqFailed, i + 1); say(sprintf("copilot: %d won't start", i + 1)); return 1; }
                    say(sprintf("copilot: %d didn't fire, mixture off, again", i + 1));
                    seqK -= 2;                           # back to energizing (the timer adds one)
                    return 1;
                }
                return 0;
            });
            append(st, func(t) {                         # warm up: throttle for 1,000 rpm (the checklist)
                var rpm = num(eng[i].e.getPath() ~ "/rpm");
                var th = num("/controls/engines/engine[" ~ i ~ "]/throttle");
                C(i, "throttle", clamp(th + clamp((1000 - rpm) * 0.00004, -0.01, 0.01), 0.02, 0.3));
                return t >= 12;
            });
        })(i);
    }
    append(st, func(t) {
        var names = "";
        foreach (var n; seqFailed) names ~= (names == "" ? "" : ", ") ~ n;
        if (size(seqFailed)) say("copilot: engine " ~ names ~ " didn't start; the others are running");
        else say("copilot: all four started; warm up at 1,000 rpm to 40 C oil");
        return 1;
    });
    return st;
};

var stopSteps = func {
    var st = [];
    append(st, func(t) {
        say("copilot: shutting down, 1,200 rpm for 30 s, then idle cut-off");
        for (var i = 0; i < N; i += 1) { C(i, "throttle", 0.15); C(i, "propeller-pitch", 1); }
        setprop("/controls/engines/mga-turbo-dial", 0);
        return 1;
    });
    append(st, func(t) { return t >= 30; });
    append(st, func(t) { for (var i = 0; i < N; i += 1) { C(i, "mixture", 0); C(i, "throttle", 0); } return 1; });
    append(st, func(t) {
        var turning = 0;
        for (var i = 0; i < N; i += 1) if (num(eng[i].e.getPath() ~ "/rpm") > 50) turning = 1;
        if (turning and t < 60) return 0;
        for (var i = 0; i < N; i += 1) { C(i, "magnetos", 0); C(i, "fuel-pump", 0); }
        say("copilot: engines stopped, ignition and booster pumps off");
        return 1;
    });
    return st;
};

var copilotStart = func seqRun("start", startSteps());
var copilotStop = func seqRun("stop", stopSteps());
var copilot = func {
    var any = 0;
    for (var i = 0; i < N; i += 1) if (eng[i].e.getValue("running")) any = 1;
    if (any) copilotStop(); else copilotStart();
};

# ---------------------------------------------------------------- flights that start in the air
var airborne = func {
    # A flight started in the air begins in climb or cruise trim: engines running, auto-rich, 2,300 rpm,
    # turbo dial 6 (about 42 in with the throttles open). Throttles are left to the start (mga-airstart sets them).
    setprop("/controls/electric/battery-switch", 1);
    setprop("/controls/engines/mga-turbo-dial", 6);
    for (var i = 0; i < N; i += 1) {
        C(i, "mixture", 1); C(i, "magnetos", 3); C(i, "fuel-pump", 1);
        C(i, "propeller-pitch", (2300 - GOV_LOW) / (GOV_HIGH - GOV_LOW));
        setprop("/controls/electric/engine[" ~ i ~ "]/generator", 1);
    }
    # Elevator trim for about 150 kt IAS hands off (measured on the cloud bench at 25,000 ft: level at 154 kt
    # needs -0.03 net elevator, at 168 kt +0.01). The stock 0.13 nose-down trim dived the new flight model.
    setprop("/controls/flight/elevator-trim", -0.04);
    # the waste gates are where the regulator had them in flight (the electrical system starts 5 s later)
    var d = 6; var target = 29.92 + (46 - 29.92) * d / 8;
    foreach (var E; eng) { E.wg = target / WG_REF; E.boost = 1; }
    say("in the air: engines set for climb (auto-rich, 2,300 rpm, turbo dial 6)");
};

# Start at once, not at fdm-initialized: YASim integrates before that signal, and an in-air start whose engine
# inputs are still zero (no magnetos, no fuel) windmills its propellers into a runaway in those first frames.
if (!getprop("/sim/presets/onground")) { guard.on = 1; airborne(); }
for (var i = 0; i < N; i += 1) step(i, 0);
loop.start();
setlistener("/sim/signals/fdm-initialized", func(v) {
    if (!v.getBoolValue()) return;
    if (!getprop("/sim/presets/onground")) airborne();     # again, after the aircraft's own start-up scripts
    say("ready: R-1820-97s with turbos, governed feathering props, inertia starters (copilot start: } key)");
}, 1, 0);

var dialog = gui.Dialog.new("/sim/gui/dialogs/mga-b17-engines/dialog", "Aircraft/B-17/Dialogs/mga-b17-engines.xml");
