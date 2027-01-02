# mga-oxygen: the B-17's WWII oxygen system, with the blinkers (fgfs-mga, GPL-2.0-or-later), 2027-01-01.
#
# User: "they had a blinker flow rate for o2", "Add the blinkers", "yeah total ww2 realism", "without the war".
# FlightGear's FGAddon B-17 has no oxygen system at all, and FlightGear has no hypoxia model, so this add-on
# adds both, for the B-17 only (it stays idle in every other aircraft):
#   - ten crew stations, each with an A-12 demand regulator (AUTO-MIX ON/OFF, EMERGENCY valve), a K-1
#     pressure gauge and an A-3 "blinking eye" flow indicator that opens on each breath;
#   - four systems of 18 G-1 cylinders (front left 5, front right 4, left rear 6, right rear 3), drawn down by
#     each man's breathing, the regulator's mix at cabin altitude, and the cold (gas law);
#   - breathing, mask ice, loose hoses and hypoxia (time of useful consciousness from the 1944 manual);
#   - the crew's oxygen checks on the interphone, the crew's own habits from the manuals, a crewman sent back
#     on a walk-around bottle when a station doesn't answer, and the copilot reviving a pilot who passes out.
# No guns, bombs or combat: aircraft systems only. Sources and estimates: Nasal/core.nas, README.md,
# DECISIONS.md. State for tests and the board log: /sim/mga-oxygen/.

var VERSION = "1.0.0";
var C = nil;                      # core.nas namespace
var stateN = props.globals.getNode("/sim/mga-oxygen", 1);
var crew = nil; var systems = nil;
var lastT = nil; var timer = nil; var pubT = 0;
var queue = [];                   # interphone lines waiting: [sim time, channel, text, func or nil]
var check = {next: 600, running: 0, missed: [], sent: 0, autoSendAt: nil, count: 0};
var reports = [];                 # per station: [text, sim time]
var overlay = nil;
var now = func { return getprop("/sim/time/elapsed-sec") or 0; };
var note = func(t) { print("mga-oxygen: ", t); };   # print(): shows at FlightGear's default log level
var rnd = func { return rand(); };
var opt = func(name, dflt) { var v = stateN.getValue("settings/" ~ name); return v == nil ? dflt : v; };

var is_b17 = func {
    if (stateN.getValue("any-aircraft")) return 1;
    var id = string.lc(getprop("/sim/aircraft") or "");
    var dir = getprop("/sim/aircraft-dir") or "";
    return id == "b17" or find("b17", id) == 0 or find("/B-17", dir) >= 0;
};

# ---- environment ------------------------------------------------------------------------------------------
# The B-17 is unpressurised: cabin pressure is the static pressure. It is heated very little: estimate the nose
# and flight deck 8 C above the outside air and the open waist 2 C above (the waist windows were open).
var env_for = func(m) {
    var p = (getprop("/environment/pressure-inhg") or 29.92) * 25.4;
    var oat = getprop("/environment/temperature-degc"); if (oat == nil) oat = 15;
    return {p_mmhg: p, temp_c: oat + (m.x_ft < 30 ? 8 : 2)};
};
var cabin_ft = func { return C.pressure_alt_ft((getprop("/environment/pressure-inhg") or 29.92) * 25.4); };
var is_night = func { return (getprop("/sim/time/sun-angle-rad") or 0) > 96 * D2R; };

# ---- interphone -------------------------------------------------------------------------------------------
# The copilot's lines go to FlightGear's copilot channel, the rest of the crew to the AI channel (both shown on
# screen and spoken when FlightGear's voices are on). Every line is also in the log.
var say = func(who, text, delay=0, fn=nil) {
    append(queue, [now() + delay, who, text, fn]);
};
var flush_queue = func {
    var t = now(); var keep = [];
    foreach (var q; queue) {
        if (q[0] > t) { append(keep, q); continue; }
        if (q[2] != nil and q[2] != "") {
            var line = q[1] ~ ": " ~ q[2];
            setprop(q[1] == "Copilot" ? "/sim/messages/copilot" : "/sim/messages/ai-plane", line);
            note("interphone " ~ line);
        }
        if (q[3] != nil) call(q[3], [], nil, nil, var err = []);
    }
    queue = keep;
};
var report = func(i, text) { reports[i] = [text, now()]; };

# Who calls the checks: the copilot ([SAA]: "Co-Pilot can help"), or the bombardier ([SOP]) if the copilot
# can't.
var caller = func {
    if (C.state_of(crew[1].debt) == 0 and !crew[1].away) return 1;
    if (C.state_of(crew[2].debt) == 0 and !crew[2].away) return 2;
    return nil;
};
# [SOP] every five minutes while the crew is on oxygen; [SAA] every 10-15 minutes above 20,000 ft. Default:
# every 5 minutes above 20,000 ft, every 10 minutes from 10,000 to 20,000 ft, none below.
var interval = func {
    var set = opt("check-interval-min", 0);
    if (set > 0) return set * 60;
    var c = cabin_ft();
    return c > 20000 ? 300 : (c > 10000 ? 600 : nil);
};

var oxygen_check = func(byHand=0) {
    if (check.running) return;
    var ci = caller();
    if (ci == nil) { note("oxygen check: nobody able to call it"); return; }
    check.running = 1; check.missed = []; check.count += 1;
    var cname = crew[ci].name;
    say(cname, "Crew, oxygen check.");
    var t = 2.5;
    forindex (var i; crew) {
        if (i == 0 or i == ci) continue;              # the pilot is the one being told; the caller answers last
        var m = crew[i];
        var st = C.state_of(m.debt);
        if (m.away) { t += 1; continue; }             # off the interphone on a walk-around bottle, known to be away
        if (st == 0) { (func(i, t) say(crew[i].name, crew[i].name ~ ", OK.", t, func report(i, "OK")))(i, t); t += 2.2; }
        elsif (st == 1) {
            (func(i, t) say(crew[i].name, crew[i].name ~ "... uh... OK.", t + 3, func report(i, "slow, slurred")))(i, t);
            t += 5.5;
        } else { append(check.missed, i); t += 2.5; }
    }
    say(cname, cname ~ ", OK.", t, func report(ci, "OK"));
    t += 3;
    say("", "", t, func recall(ci));
    note(sprintf("oxygen check %d (%s), cabin %d ft", check.count, byHand ? "asked for" : "scheduled", cabin_ft()));
};
var recall = func(ci) {
    var still = [];
    foreach (var i; check.missed) if (C.state_of(crew[i].debt) == 2) append(still, i);
    if (!size(still)) { check.running = 0; check.missed = []; return; }
    var cname = crew[ci].name; var t = 0;
    foreach (var i; still) { say(cname, crew[i].name ~ ", oxygen check!", t); t += 4; }
    say("", "", t + 5, func {
        var none = [];
        foreach (var i; still) if (C.state_of(crew[i].debt) == 2) { append(none, i); report(i, "no answer"); }
        check.missed = none; check.running = 0;
        if (size(none)) {
            var names = []; foreach (var i; none) append(names, string.lc(crew[i].name));
            say(cname, "Pilot, no answer from the " ~ string.join(" and the ", names) ~ ".");
            check.autoSendAt = now() + 45;
        }
    });
};

# ---- sending a crewman back on a walk-around bottle --------------------------------------------------------
# [SAA] A-4 walk-around bottle with A-13 regulator, good for only a few minutes (estimate 180 s at a crawl);
# a portable recharger hose at every station, so he refills it where he goes.
var BOTTLE_S = 180;
var walk_s = func(a, b) { return 10 + math.abs(crew[a].x_ft - crew[b].x_ft); };   # estimate: 1 ft/s on the catwalk
var pick_helper = func(target) {
    var best = nil; var bd = 1e9;
    forindex (var i; crew) {
        if (i <= 1 or i == target) continue;          # the pilots fly the ship
        var m = crew[i];
        if (m.away or C.state_of(m.debt) != 0 or m.task != nil) continue;
        var d = math.abs(m.x_ft - crew[target].x_ft);
        if (d < bd) { bd = d; best = i; }
    }
    return best;
};
var send_help = func(target=nil) {
    if (target == nil) { if (!size(check.missed)) { note("send: no station waiting"); return; } target = check.missed[0]; }
    var h = pick_helper(target);
    check.autoSendAt = nil;
    if (h == nil) { say("Copilot", "Nobody free to go back to the " ~ string.lc(crew[target].name) ~ "."); return; }
    var m = crew[h];
    m.task = {target: target, phase: "going", t: walk_s(h, target)};
    m.away = 1; m.bottle_s = BOTTLE_S;
    var rm = []; foreach (var i; check.missed) if (i != target) append(rm, i); check.missed = rm;
    say(m.name, "Going to check the " ~ string.lc(crew[target].name) ~ " on a walk-around bottle.");
    note(sprintf("%s sent to the %s (%d s walk)", m.name, crew[target].name, m.task.t));
};
var helper_step = func(h, dt) {
    var m = crew[h]; var k = m.task; if (k == nil) return;
    if (C.state_of(m.debt) != 0) return;            # he's in trouble himself; the bottle rules apply
    k.t -= dt;
    if (k.phase == "going" and k.t <= 0) {
        var x = crew[k.target]; var found = [];
        m.bottle_s = BOTTLE_S;                        # refilled from the recharger hose at the station
        if (!x.mask) { x.mask = 1; append(found, "mask off"); }
        if (!x.hose) { x.hose = 1; append(found, "hose pulled loose"); }
        if (x.ice > 0.5) { x.ice = 0; x.next_squeeze = 240; append(found, "mask frozen"); }
        if (x.leak > 0.3) { x.leak = 0; append(found, "mask not sealed"); }
        if (C.state_of(x.debt) == 2) { x.emerg = 0.25; append(found, "out cold, emergency valve cracked"); }
        say(m.name, "At the " ~ string.lc(x.name) ~ ": " ~ (size(found) ? string.join(", ", found) : "he looks all right") ~ ".");
        k.phase = "tending"; k.t = 120;
    } elsif (k.phase == "tending") {
        var x = crew[k.target];
        if (C.state_of(x.debt) == 0 or k.t <= 0) {
            if (x.emerg > 0) x.emerg = 0;             # [SAA] use it only to revive, then shut it TIGHT
            say(m.name, C.state_of(x.debt) == 0 ? "The " ~ string.lc(x.name) ~ " is coming round. Emergency valve shut. Going back."
                                              : "Can't bring the " ~ string.lc(x.name) ~ " round. Emergency valve shut. Going back.");
            report(k.target, C.state_of(x.debt) == 0 ? "revived" : "still out");
            k.phase = "back"; k.t = walk_s(h, k.target);
        }
    } elsif (k.phase == "back" and k.t <= 0) {
        m.away = 0; m.task = nil;
        say(m.name, "Back on my station.");
    }
};

# ---- the copilot and the pilot ----------------------------------------------------------------------------
var pilotWatch = {outFor: 0, reminded: 0, reviving: 0, blueNag: 0};
var pilot_watch = func(dt) {
    var p = crew[0]; var co = crew[1];
    var coOk = C.state_of(co.debt) == 0;
    var c = cabin_ft();
    if (opt("pilot-manual", 1)) {
        if (c > 12000 and !p.mask and coOk and now() - pilotWatch.reminded > 60) {
            pilotWatch.reminded = now();
            say("Copilot", "Pilot, we're above twelve thousand. Your mask.");
        }
        if (c < 9000) pilotWatch.reminded = 0;
    }
    if (C.state_of(p.debt) == 2) pilotWatch.outFor += dt; else pilotWatch.outFor = 0;
    if (pilotWatch.outFor > 12 and coOk and !pilotWatch.reviving) {   # estimate: he notices in about 12 s
        pilotWatch.reviving = 1;
        p.mask = 1; p.hose = 1; p.ice = 0; p.emerg = 0.25;
        say("Copilot", "Pilot's out! Mask on him, emergency valve open. I have the airplane.");
        note("pilot unconscious; copilot revived him with the emergency valve");
    }
    if (pilotWatch.reviving and C.state_of(p.debt) == 0) {
        p.emerg = 0; pilotWatch.reviving = 0; pilotWatch.blueNag = now();
        say("Copilot", "You're back with us. Emergency valve shut. Check your mask and your blinker.");
    }
    if (p.mask and p.sat < C.BLUE_SPO2 and C.state_of(p.debt) == 0 and p.emerg == 0 and !pilotWatch.reviving
        and coOk and now() - pilotWatch.blueNag > 90) {
        pilotWatch.blueNag = now();
        say("Copilot", "Pilot, your fingernails are blue. Check your mask.");
    }
};

# Dark view while the player's pilot is hypoxic (FlightGear has no hypoxia effect of its own).
var overlay_update = func {
    if (overlay == nil) return;
    var on = opt("dim-view", 1);
    var d = crew[0].debt;
    var a = !on ? 0 : (d < C.HAZY ? 0 : (d < 1 ? 0.15 + 0.6 * (d - C.HAZY) / (1 - C.HAZY) : 0.96));
    var w = getprop("/sim/startup/xsize") or 1920; var h = getprop("/sim/startup/ysize") or 1080;
    overlay.box.reset().rect(0, 0, w, h).setColorFill(0.02, 0.02, 0.05, a);
    overlay.txt.setTranslation(w / 2, h / 2).setVisible(a > 0.9);
    overlay.group.setVisible(a > 0);
};

# ---- low pressure call-outs -------------------------------------------------------------------------------
var pressure_calls = func {
    forindex (var j; systems) {
        var s = systems[j];
        foreach (var lim; [100, C.MIN_PSI]) {
            var key = "w" ~ lim;
            if (s.psi < lim and !s[key]) {
                s[key] = 1;
                var who = nil;
                forindex (var i; crew) if (i > 0 and crew[i].sys == j and !crew[i].away and C.state_of(crew[i].debt) == 0) { who = i; break; }
                if (who != nil)
                    say(crew[who].name, s.name ~ " oxygen down to " ~ lim ~ " pounds" ~ (lim == C.MIN_PSI ? ". Time to go down." : "."));
                note(sprintf("%s system under %d psi", s.name, lim));
            }
            if (s.psi > lim + 20) s[key] = 0;
        }
    }
};

# ---- random trouble ---------------------------------------------------------------------------------------
# Estimates, off with Settings > Crew trouble: a crewman who moves about pulls his hose loose about once in
# 6 hours; a man skips a mask squeeze 15% of the time. Nothing else is random.
var trouble = func(dt) {
    if (!opt("crew-trouble", 1)) return;
    forindex (var i; crew) {
        var m = crew[i];
        if (i == 0 or !m.mobile or !m.mask or !m.hose or m.away) continue;
        if (rnd() < dt / (6 * 3600)) { m.hose = 0; note(m.name ~ ": hose pulled loose"); }
        if (m.next_squeeze <= dt and rnd() < 0.15) m.next_squeeze += 240;   # forgot this time
    }
};

# ---- main loop --------------------------------------------------------------------------------------------
var tick = func {
    var t = now();
    if (lastT == nil) { lastT = t; return; }
    var dt = t - lastT; lastT = t;
    if (dt <= 0) return;                             # paused
    if (dt > 1) dt = 1;
    var c = cabin_ft();
    var e0 = env_for(crew[0]);
    var did = C.crew_habits(crew, e0, dt, {night: is_night(), pilot_manual: opt("pilot-manual", 1), rand: rnd});
    foreach (var d; did) if (d[1] != "mask off" and d[1] != "mask on") note(crew[d[0]].name ~ ": " ~ d[1]);
    trouble(dt);
    var used = [0, 0, 0, 0];
    forindex (var i; crew) {
        var m = crew[i];
        used[m.sys] += C.breathe(m, systems[m.sys], env_for(m), dt);
        if (m.task != nil) helper_step(i, dt);
    }
    forindex (var j; systems)
        C.system_step(systems[j], used[j], (getprop("/environment/temperature-degc") or 15) + (j < 2 ? 8 : 2) + 273.15, dt);
    pilot_watch(dt);
    pressure_calls();
    var iv = interval();
    if (iv == nil) check.next = t + 60;
    elsif (t >= check.next) { oxygen_check(); check.next = t + iv; }
    if (check.autoSendAt != nil and t >= check.autoSendAt and size(check.missed)) send_help();
    flush_queue();
    overlay_update();
    if (t - pubT >= 0.5) { pubT = t; publish(c); }
    if (win != nil) panel_update();
};

var publish = func(c) {
    stateN.setDoubleValue("cabin-alt-ft", c);
    forindex (var i; crew) {
        var m = crew[i]; var n = stateN.getNode("station[" ~ i ~ "]", 1);
        n.setValue("id", m.id); n.setValue("name", m.name); n.setValue("system", systems[m.sys].id);
        n.setBoolValue("mask", m.mask); n.setBoolValue("hose", m.hose); n.setBoolValue("automix", m.automix);
        n.setDoubleValue("emergency-turns", m.emerg); n.setDoubleValue("ice", m.ice);
        n.setBoolValue("blinker", m.blinker); n.setDoubleValue("fio2", m.fi);
        n.setDoubleValue("equivalent-alt-ft", m.eaa); n.setDoubleValue("spo2", m.sat);
        n.setDoubleValue("debt", m.debt); n.setIntValue("state", C.state_of(m.debt)); n.setBoolValue("away", m.away);
        n.setValue("last-report", reports[i][0]);
    }
    forindex (var j; systems) {
        var n = stateN.getNode("system[" ~ j ~ "]", 1); var s = systems[j];
        n.setValue("id", s.id); n.setIntValue("cylinders", s.cyls); n.setDoubleValue("psi", s.psi);
        n.setDoubleValue("man-hours", s.mh); n.setDoubleValue("temp-degc", s.temp_k - 273.15);
    }
    stateN.setIntValue("checks", check.count);
};

# ---- the panel (canvas) -----------------------------------------------------------------------------------
# The pilot sees his own panel and the copilot's beside him; the rest of the ship only through the interphone,
# unless Instructor view is on.
var win = nil; var ui = {};
var FONT = "LiberationFonts/LiberationSans-Regular.ttf"; var FONT_B = "LiberationFonts/LiberationSans-Bold.ttf";
var W = 820; var H = 372;
var txt = func(g, x, y, size, align, s="", font=nil) {
    return g.createChild("text").setFont(font == nil ? FONT : font).setFontSize(size, 1).setAlignment(align)
        .setColor(0.92, 0.9, 0.84).setTranslation(x, y).setText(s);
};
var button = func(g, x, y, w, h, label, cb) {
    var b = g.createChild("group");
    var r = b.createChild("path").rect(x, y, w, h, {"border-radius": 3}).setColorFill(0.22, 0.22, 0.2)
        .setColor(0.5, 0.48, 0.42).setStrokeLineWidth(1);
    var t = b.createChild("text").setFont(FONT_B).setFontSize(11, 1).setAlignment("center-center")
        .setColor(0.95, 0.93, 0.86).setTranslation(x + w / 2, y + h / 2 + 1).setText(label);
    b.addEventListener("click", func cb());
    return {g: b, r: r, t: t};
};
# One regulator panel: K-1 gauge (0-500 psi), A-3 blinking eye, AUTO-MIX, EMERGENCY, and for the pilot MASK,
# SQUEEZE MASK and his nail colour.
var station_panel = func(root, x, i, full) {
    var g = root.createChild("group"); var p = {};
    g.createChild("path").rect(x, 8, 200, H - 16, {"border-radius": 6}).setColorFill(0.13, 0.14, 0.13)
        .setColor(0.35, 0.35, 0.32).setStrokeLineWidth(1);
    txt(g, x + 100, 26, 14, "center-baseline", crew[i].name ~ " - " ~ systems[crew[i].sys].name, FONT_B);
    var cx = x + 100; var cy = 98; var r = 56;
    g.createChild("path").circle(r, cx, cy).setColorFill(0.05, 0.05, 0.05).setColor(0.6, 0.58, 0.5).setStrokeLineWidth(2);
    for (var v = 0; v <= 500; v += 50) {
        var a = (-135 + 270 * v / 500) * D2R; var l = math.mod(v, 100) == 0 ? 10 : 5;
        g.createChild("path").moveTo(cx + (r - 2) * math.sin(a), cy - (r - 2) * math.cos(a))
            .lineTo(cx + (r - 2 - l) * math.sin(a), cy - (r - 2 - l) * math.cos(a)).setColor(0.9, 0.88, 0.8).setStrokeLineWidth(1.5);
        if (math.mod(v, 100) == 0)
            txt(g, cx + (r - 22) * math.sin(a), cy - (r - 22) * math.cos(a) + 4, 10, "center-baseline", v ~ "");
    }
    txt(g, cx, cy + 38, 9, "center-baseline", "OXYGEN");
    txt(g, cx, cy + 48, 7, "center-baseline", "LBS. PER SQ. IN.");
    p.needle = g.createChild("path").moveTo(0, 8).lineTo(0, -(r - 8)).setColor(0.95, 0.9, 0.6).setStrokeLineWidth(2.5)
        .setTranslation(cx, cy);
    # blinking eye: a lit window behind two dark lids that part while gas flows
    var bx = x + 55; var by = 166; var bw = 90; var bh = 34;
    g.createChild("path").rect(bx - 3, by - 3, bw + 6, bh + 6, {"border-radius": 17}).setColorFill(0.02, 0.02, 0.02);
    g.createChild("path").rect(bx, by, bw, bh, {"border-radius": 15}).setColorFill(0.98, 0.93, 0.55);
    p.lidTop = g.createChild("path").rect(0, 0, bw, bh / 2).setColorFill(0.08, 0.08, 0.08).setTranslation(bx, by);
    p.lidBot = g.createChild("path").rect(0, -bh / 2, bw, bh / 2).setColorFill(0.08, 0.08, 0.08).setTranslation(bx, by + bh);
    txt(g, cx, by + bh + 14, 9, "center-baseline", "FLOW INDICATOR");
    p.automix = button(g, x + 12, 232, 86, 24, "", func { crew[i].automix = !crew[i].automix; });
    p.emerg = button(g, x + 102, 232, 86, 24, "", func { crew[i].emerg = crew[i].emerg > 0 ? 0 : 0.25; });
    if (full) {
        p.mask = button(g, x + 12, 262, 86, 24, "", func { crew[i].mask = !crew[i].mask; crew[i].hose = 1; });
        button(g, x + 102, 262, 86, 24, "SQUEEZE MASK", func { crew[i].ice = 0; });
        txt(g, x + 14, 312, 11, "left-baseline", "Fingernails");
        p.nails = g.createChild("path").rect(x + 90, 300, 40, 16, {"border-radius": 7});
    }
    p.info = txt(g, x + 100, H - 20, 10, "center-baseline", "");
    return p;
};
var panel_build = func {
    win = canvas.Window.new([W, H], "dialog").setTitle("B-17 oxygen");
    win.del = func { var w = me; call(canvas.Window.del, [], me); if (win == w) win = nil; };
    var cv = win.createCanvas().set("background", "#0c0d0c");
    var root = cv.createGroup();
    ui.p = [station_panel(root, 8, 0, 1), station_panel(root, 214, 1, 0)];
    var x = 424;
    txt(root, x, 26, 14, "left-baseline", "Crew on the interphone", FONT_B);
    ui.rows = []; setsize(ui.rows, size(crew));
    for (var i = 2; i < size(crew); i += 1) {
        var y = 48 + (i - 2) * 24;
        ui.rows[i] = {
            name: txt(root, x, y, 12, "left-baseline", crew[i].name, FONT_B),
            last: txt(root, x + 120, y, 12, "left-baseline", ""),
            dot: root.createChild("path").circle(5, x + 380, y - 4),
        };
    }
    ui.bar = txt(root, x, 252, 11, "left-baseline", "");
    button(root, x, 264, 124, 26, "OXYGEN CHECK", func oxygen_check(1));
    ui.send = button(root, x + 132, 264, 124, 26, "SEND SOMEONE", func send_help());
    ui.instr = button(root, x, 298, 124, 24, "", func stateN.setBoolValue("settings/instructor", !opt("instructor", 0)));
    ui.trouble = button(root, x + 132, 298, 124, 24, "", func stateN.setBoolValue("settings/crew-trouble", !opt("crew-trouble", 1)));
    ui.pman = button(root, x + 264, 298, 124, 24, "", func stateN.setBoolValue("settings/pilot-manual", !opt("pilot-manual", 1)));
    ui.sys = txt(root, x, 342, 11, "left-baseline", "");
    panel_update();
};
var panel_update = func {
    var t = now(); var instr = opt("instructor", 0);
    forindex (var k; ui.p) {
        var p = ui.p[k]; var m = crew[k]; var s = systems[m.sys];
        p.needle.setRotation((-135 + 270 * math.min(s.psi, 500) / 500) * D2R);
        var f = m.blinker ? 0.12 : 1.0;           # lids nearly gone while gas flows, shut between breaths
        p.lidTop.setScale(1, f); p.lidBot.setScale(1, f);
        p.automix.t.setText("AUTO-MIX " ~ (m.automix ? "ON" : "OFF"));
        p.emerg.t.setText(m.emerg > 0 ? "EMERG 1/4 OPEN" : "EMERG SHUT");
        p.emerg.r.setColorFill(m.emerg > 0 ? [0.5, 0.15, 0.1] : [0.22, 0.22, 0.2]);
        if (contains(p, "mask")) {
            p.mask.t.setText(m.mask ? "MASK ON" : "MASK OFF");
            var b = C.clamp01((92 - m.sat) / 20);
            p.nails.setColorFill(0.93 - 0.45 * b, 0.62 - 0.1 * b, 0.62 + 0.25 * b);
        }
        p.info.setText(instr ? sprintf("%.0f psi  equiv %d ft  SpO2 %d%%  ice %.0f%%", s.psi, m.eaa, m.sat, m.ice * 100)
                             : sprintf("cabin %d ft  %s", cabin_ft(), k == 0 and C.state_of(m.debt) ? "you feel odd" : ""));
    }
    for (var i = 2; i < size(crew); i += 1) {
        var r = ui.rows[i]; var m = crew[i];
        var rep = reports[i];
        var ago = rep[1] == nil ? "" : sprintf(" (%d min ago)", (t - rep[1]) / 60);
        r.last.setText(m.away ? "away on a walk-around bottle" : rep[0] ~ ago);
        r.dot.setVisible(instr);
        r.dot.setColorFill(C.state_of(m.debt) == 2 ? [0.9, 0.2, 0.15] : (m.blinker ? [1, 0.93, 0.5] : [0.25, 0.25, 0.22]));
    }
    var iv = interval();
    ui.bar.setText(iv == nil ? "No oxygen checks below 10,000 ft" : sprintf("Next check in %d s (every %d min)", math.max(0, check.next - t), iv / 60));
    ui.send.g.setVisible(size(check.missed) > 0);
    ui.instr.t.setText(instr ? "INSTRUCTOR ON" : "INSTRUCTOR OFF");
    ui.trouble.t.setText(opt("crew-trouble", 1) ? "TROUBLE ON" : "TROUBLE OFF");
    ui.pman.t.setText(opt("pilot-manual", 1) ? "MY MASK: ME" : "MY MASK: CREW");
    var sl = [];
    foreach (var s; systems) append(sl, sprintf("%s %.0f", s.name, s.psi));
    ui.sys.setText(instr ? string.join("   ", sl) ~ " psi" : "");
};
var toggle = func {
    if (crew == nil) { note("not a B-17: nothing to show"); return; }
    if (win == nil) panel_build(); else { win.del(); }
};

# ---- start ------------------------------------------------------------------------------------------------
var start = func {
    var psi = opt("start-psi", C.FULL_PSI);
    var tk = (getprop("/environment/temperature-degc") or 15) + 273.15;
    crew = C.new_crew(); systems = C.new_systems(psi, C.T_FILL_K);
    forindex (var j; systems) { systems[j].temp_k = tk; systems[j].psi = C.psi_of(systems[j].mh, systems[j].cyls, tk); systems[j].w100 = 0; systems[j].w50 = 0; }
    reports = []; setsize(reports, size(crew)); forindex (var i; reports) reports[i] = ["no check yet", nil];
    queue = []; check = {next: now() + (opt("check-interval-min", 0) > 0 ? opt("check-interval-min", 0) * 60 : 600), running: 0, missed: [], sent: 0, autoSendAt: nil, count: 0};
    pilotWatch = {outFor: 0, reminded: 0, reviving: 0, blueNag: 0};
    lastT = nil;
    forindex (var i; crew) if (crew[i].emerg != 0) crew[i].emerg = 0;   # [SAA] emergency valves TIGHTLY off
    note(sprintf("flight start: 4 systems, 18 G-1 cylinders at %.0f psi (filled to %d at 15 C), emergency valves shut, cabin %d ft",
                 systems[0].psi, psi, cabin_ft()));
};
var main = func(addon) {
    globals["mgaOxygen"] = {toggle: toggle, check: func oxygen_check(1), send: func send_help(),
                            squeeze: func { if (crew != nil) crew[0].ice = 0; },
                            mask: func { if (crew != nil) { crew[0].mask = !crew[0].mask; crew[0].hose = 1; } },
                            automix: func { if (crew != nil) crew[0].automix = !crew[0].automix; },
                            crew: func crew, systems: func systems};
    var ns = "mgaOxygenCore";
    io.load_nasal(addon.basePath ~ "/Nasal/core.nas", ns);
    C = globals[ns];
    if (!is_b17()) { note("idle (" ~ (getprop("/sim/aircraft") or "?") ~ " is not a B-17)"); return; }
    start();
    var desk = canvas.getDesktop();
    overlay = {group: desk.createChild("group", "mga-oxygen-hypoxia")};
    overlay.box = overlay.group.createChild("path");
    overlay.txt = overlay.group.createChild("text").setFont(FONT_B).setFontSize(28, 1).setAlignment("center-center")
        .setColor(0.7, 0.7, 0.75).setText("You have passed out from lack of oxygen");
    overlay.group.setVisible(0);
    timer = maketimer(0.1, func call(tick, [], nil, nil, var err = []) or (size(err) and note("tick: " ~ err[0])));
    timer.start();
    setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) { start(); if (win == nil) panel_build(); } }, 0, 0);
    if (getprop("/sim/signals/fdm-initialized")) panel_build();
    note("ready " ~ VERSION ~ " (B-17: 10 stations, A-12 regulators, blinkers; Oxygen menu)");
};
