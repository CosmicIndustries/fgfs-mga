# wildlife-probe: watches mga-wildlife from outside, every frame, on the bench (fgfs-mga, GPL-2.0-or-later).
# It reads only the slot positions the renderer reads, so it checks what you would see:
#  - no animal moves faster over the ground than its top airspeed plus the wind (no teleports);
#  - no animal's speed changes faster than its acceleration limit allows;
#  - every visible animal stays above the ground under it;
# and logs one "wildlife-probe:" line a second with the counts, splats and strikes.
# Limits must match Nasal/wildlife.nas SPECIES (checked by test_contract.py).
var LIM = { sparrow: [13.0, 8.0], dragonfly: [9.0, 15.0], swarm: [1.5, 1.0], tvulture: [11.0, 10.0], bvulture: [12.0, 10.0] };
# vultures: airspeed (Nasal/soaring.nas) plus 1 m/s for the climb, sink or dive; acceleration not stepped there
var FT = 0.3048;
var last = {};
var bad = { speed: 0, accel: 0, ground: 0 };
var worst = { speed: 0, accel: 0, ground_speed: 0 };
# how many of a kind's slots have a holiday switch on (the red nose, the pilgrim hat)
var slots_set = func(kind, prop) {
    var n = 0;
    foreach (var c; props.globals.getNode("/sim/mga-wildlife/slot", 1).getChildren(kind))
        if (c.getValue("visible") and c.getValue(prop)) n += 1;
    return n;
};
# Which songbirds are flying: how many kinds, and whether any is not the plain small songbird.
var bird_kinds = func {
    var seen = {};
    foreach (var a; mgaWildlife.agents) {
        var inf = mgaWildlife.info[a.id];
        if (inf.kind == "sparrow" and inf.bird != nil) seen[inf.bird.name] = 1;
    }
    return seen;
};
var GLIM = { deer: 13.0, coyote: 15.0, frog: 2.5, hog: 13.0, turkey: 13.0, rabbit: 8.0 };   # = Nasal/ground.nas run speeds (frog: 0.8 m in 0.35 s; turkey: flying)
var frames = 0;
var ground_strikes = func { getprop("/sim/mga-wildlife/strike/last/ground") ? 1 : 0 };
var t_log = 0;
var habs = func {
    var out = "";
    foreach (var c; ["built", "open", "scrub", "wet", "forest", "water", "barren", "unknown"])
        out ~= c ~ ":" ~ (getprop("/sim/mga-wildlife/habitat/" ~ c) or 0) ~ ",";
    return out;
};
var main = func(addon) {
    var t = maketimer(0, func {
        var dt = getprop("/sim/time/delta-sec") or 0;
        if (dt <= 0) return;
        frames += 1;
        var wf = [getprop("/environment/wind-from-east-fps") or 0, getprop("/environment/wind-from-north-fps") or 0];
        var wind = math.sqrt(wf[0] * wf[0] + wf[1] * wf[1]) * FT;
        var root = props.globals.getNode("/sim/mga-wildlife/slot");
        if (root == nil) return;
        foreach (var kind; ["sparrow", "dragonfly", "swarm", "tvulture", "bvulture"]) {
            foreach (var n; root.getChildren(kind)) {
                var key = kind ~ n.getIndex();
                if (!n.getValue("visible")) { delete(last, key); continue; }
                var id = n.getValue("id");
                var tt = n.getValue("t");
                var c = geo.Coord.new().set_latlon(n.getValue("latitude-deg"), n.getValue("longitude-deg"), n.getValue("elevation-ft") * FT);
                if (contains(last, key) and last[key].id == id) {
                    var L = last[key];
                    var dts = tt - L.t;           # the add-on's own time between the two drawn positions
                    if (dts > 0) {
                        var v = L.c.direct_distance_to(c) / dts;
                        # Drawn speed may exceed the step speed by up to accel x step time while a step's correction fades.
                        var vmax = LIM[kind][0] + wind + LIM[kind][1] * 0.2 + 0.3;   # 0.2 s steps for far flocks
                        if (v > worst.speed) worst.speed = v;
                        if (v > vmax) { bad.speed += 1; logprint(LOG_WARN, sprintf("wildlife-probe: %s %s at %.1f m/s (max %.1f)", kind, id, v, vmax)); }
                        L.c = c; L.t = tt;
                    }
                    # Acceleration from the add-on's 10-a-second step positions: the speed over one step
                    # can't differ from the speed over the step before by more than the limit allows.
                    var kt = n.getValue("k-t");
                    if (kt != nil and kt > L.kt + 1e-6) {
                        var kc = geo.Coord.new().set_latlon(n.getValue("k-lat"), n.getValue("k-lon"), n.getValue("k-alt-m"));
                        if (L.kc != nil) {
                            var h = kt - L.kt;
                            var kv = L.kc.direct_distance_to(kc) / h;
                            # Only back-to-back steps: this sample is one step after the last (its own step
                            # length, 0.1 s or 0.2 s for a far flock), and so was the one before. A slow frame
                            # that holds two steps shows only the second, and is skipped.
                            var kh = n.getValue("k-h") or 0.1;
                            if (L.kv != nil and math.abs(h - kh) < 0.01 and L.kok) {
                                # Position integrates the step's new velocity, so kv is that velocity's size and
                                # the change happened over this step, h (0.1 s, or 0.2 s for a far flock).
                                var a = math.abs(kv - L.kv) / h;
                                if (a > worst.accel) worst.accel = a;
                                if (a > LIM[kind][1] * 1.05 + 0.05) {
                                    bad.accel += 1;
                                    if (bad.accel < 20) logprint(LOG_WARN, sprintf("wildlife-probe: %s %s speed change %.1f m/s/s", kind, id, a));
                                }
                            }
                            L.kv = kv; L.kh = h; L.kok = math.abs(h - kh) < 0.01;
                        }
                        L.kc = kc; L.kt = kt;
                        L.n += 1;
                        # Ground: about once a second per animal (geodinfo costs a scene query).
                        if (math.mod(L.n, 10) == 0) {
                            var gi = geodinfo(c.lat(), c.lon());
                            if (gi != nil and c.alt() < gi[0] - 0.2) {
                                bad.ground += 1;
                                if (bad.ground < 20) logprint(LOG_WARN, sprintf("wildlife-probe: %s %s %.1f m below the surface (%s)", kind, id, gi[0] - c.alt(),
                                    gi[1] != nil and gi[1].names != nil ? gi[1].names[0] : "?"));
                            }
                        }
                    }
                } else {
                    last[key] = { id: id, c: c, t: tt, kc: nil, kt: -1, kv: nil, kh: 0, kok: 0, n: 0 };
                }
            }
        }
        # Ground animals: drawn speed, and never below the ground (about once a second each).
        foreach (var kind; ["deer", "coyote", "frog", "hog", "turkey", "rabbit"]) {
            foreach (var n; root.getChildren(kind)) {
                var key = kind ~ n.getIndex();
                if (!n.getValue("visible")) { delete(last, key); continue; }
                var id = n.getValue("id");
                var tt = n.getValue("t");
                var c = geo.Coord.new().set_latlon(n.getValue("latitude-deg"), n.getValue("longitude-deg"), n.getValue("elevation-ft") * FT);
                if (contains(last, key) and last[key].id == id) {
                    var L = last[key];
                    var dts = tt - L.t;
                    if (dts > 0) {
                        var v = L.c.direct_distance_to(c) / dts;
                        if (v > worst.ground_speed) worst.ground_speed = v;
                        # top speed plus the fence-jump and gallop bounce (up to about 4.5 m/s up or down)
                        if (v > GLIM[kind] + 4.5) { bad.speed += 1; logprint(LOG_WARN, sprintf("wildlife-probe: %s %s at %.1f m/s (max %.1f)", kind, id, v, GLIM[kind])); }
                        L.c = c; L.t = tt; L.n += 1;
                        if (math.mod(L.n, 20) == 0) {
                            var gi = geodinfo(c.lat(), c.lon());
                            if (gi != nil and c.alt() < gi[0] - 0.3) {
                                bad.ground += 1;
                                if (bad.ground < 20) logprint(LOG_WARN, sprintf("wildlife-probe: %s %s %.1f m below the surface", kind, id, gi[0] - c.alt()));
                            }
                        }
                    }
                } else {
                    last[key] = { id: id, c: c, t: tt, n: 0 };
                }
            }
        }
        if (getprop("/sim/mga-wildlife-probe/test-animals") and globals["wildlifeProbeDemo"] != nil) globals.wildlifeProbeDemo.head_on();
        t_log += dt;
        if (t_log >= 1) {
            t_log = 0;
            logprint(LOG_ALERT, sprintf("wildlife-probe: t=%.0f agl=%.0f sparrow=%d swarm=%d dragonfly=%d act_s=%.2f act_m=%.2f splats=%d strikes=%d insects=%d windshield=%d bad_speed=%d bad_accel=%d bad_ground=%d worst_v=%.1f worst_a=%.1f fdt=%.4f cost_ms=%.2f budget=%d hab=%s deer=%d coyote=%d frog=%d ground_v=%.1f ground_strikes=%d fled=%d flushed=%d tv=%d bv=%d hog=%d turkey=%d rabbit=%d eggs=%d dolphin=%d whale=%d blows=%d sea_up=%d surfacings=%d dived_early=%d too_close=%d rednose=%d hats=%d light=%d power=%.2f lit_noticed=%d strike_species=%s bird_kinds=%d named_birds=%d santa_passes=%d santa_vis=%d santa_d=%d",
                getprop("/sim/time/elapsed-sec") or 0, (getprop("/position/altitude-agl-ft") or 0) * FT,
                getprop("/sim/mga-wildlife/count/sparrow") or 0, getprop("/sim/mga-wildlife/count/swarm") or 0,
                getprop("/sim/mga-wildlife/count/dragonfly") or 0,
                getprop("/sim/mga-wildlife/activity/sparrow") or 0, getprop("/sim/mga-wildlife/activity/midge-swarm") or 0,
                getprop("/sim/mga-wildlife/splats/count") or 0, getprop("/sim/mga-wildlife/strike/count") or 0,
                getprop("/sim/mga-wildlife/insects/hits-total") or 0, getprop("/sim/mga-wildlife/insects/windshield-total") or 0,
                bad.speed, bad.accel, bad.ground, worst.speed, worst.accel, dt, getprop("/sim/mga-wildlife/update-ms") or 0, getprop("/sim/mga-wildlife/budget-exceeded") or 0, habs(),
                getprop("/sim/mga-wildlife/count/deer") or 0, getprop("/sim/mga-wildlife/count/coyote") or 0,
                getprop("/sim/mga-wildlife/count/frog") or 0, worst.ground_speed, ground_strikes(), getprop("/sim/mga-wildlife/ground/fled") or 0, getprop("/sim/mga-wildlife/ground/flushed") or 0,
                getprop("/sim/mga-wildlife/count/tvulture") or 0, getprop("/sim/mga-wildlife/count/bvulture") or 0,
                getprop("/sim/mga-wildlife/count/hog") or 0, getprop("/sim/mga-wildlife/count/turkey") or 0,
                getprop("/sim/mga-wildlife/count/rabbit") or 0, slots_set("egg", "visible"),
                getprop("/sim/mga-wildlife/count/dolphin") or 0, getprop("/sim/mga-wildlife/count/whale") or 0,
                slots_set("whale", "blow"), slots_set("dolphin", "visible") + slots_set("whale", "visible"),
                getprop("/sim/mga-wildlife/marine/surfacings") or 0, getprop("/sim/mga-wildlife/marine/dived-early") or 0,
                getprop("/sim/mga-wildlife/marine/too-close") or 0,
                slots_set("deer", "red-nose"), slots_set("turkey", "hat"),
                getprop("/sim/mga-wildlife/cues/landing-light") or 0, getprop("/sim/mga-wildlife/cues/engine-power") or 0,
                getprop("/sim/mga-wildlife/ground/noticed-in-light") or 0,
                string.replace(getprop("/sim/mga-wildlife/strike/last/common-name") or "none", " ", "_"),
                size(keys(bird_kinds())), size(keys(bird_kinds())) - (contains(bird_kinds(), "small songbird") ? 1 : 0),
                getprop("/sim/mga-wildlife/santa-plane/passes") or 0, slots_set("santa", "visible"),
                getprop("/sim/mga-wildlife/santa-plane/distance-m") or 0));
        }
    });
    t.start();
    var q = getprop("/sim/mga-wildlife-probe/quit-after-sec");
    if (q != nil and q > 0) maketimer(q, func {
        logprint(LOG_ALERT, "wildlife-probe: quitting after " ~ q ~ " s");
        fgcommand("exit");
    }).start();
    # Bench only: press the Wildlife window's Test sea life button for a spot in Mamala Bay, south of PHNL
    # (the Hawaii humpback zone), after the given seconds.
    var ts = getprop("/sim/mga-wildlife-probe/test-sea-at");
    if (ts != nil and ts > 0) {
        var t3 = maketimer(num(ts), func {
            var n = mgaWildlife.marine.test_ahead(geo.Coord.new().set_latlon(21.295, -157.94), 180);
            logprint(LOG_ALERT, "wildlife-probe: test sea life groups=" ~ n);
        });
        t3.singleShot = 1;
        t3.start();
    }
    # Bench only: press the Wildlife window's Test Santa's plane button after the given seconds.
    var tsp = getprop("/sim/mga-wildlife-probe/test-santa-at");
    if (tsp != nil and tsp > 0) {
        var t5 = maketimer(num(tsp), func {
            logprint(LOG_ALERT, "wildlife-probe: test santa plane=" ~ mgaWildlife.santa.test_ahead());
        });
        t5.singleShot = 1;
        t5.start();
    }
    var ta = getprop("/sim/mga-wildlife-probe/test-animals");
    logprint(LOG_ALERT, "wildlife-probe: test animals " ~ (ta == nil ? "off" : ta));
    if (ta) {
        io.load_nasal(addon.basePath ~ "/demo.nas", "wildlifeProbeDemo");
        var t2 = maketimer(3, func { globals.wildlifeProbeDemo.go(); });
        t2.singleShot = 1;
        t2.start();
    }
    # Bench only: hold the landing light on from a few seconds in. The bench Warrior has no electrical power,
    # so its own light system keeps writing the light off; the probe puts it back on each time, which stands
    # for a pilot with the switch on and the master on.
    if (getprop("/sim/mga-wildlife-probe/landing-light")) {
        var hold = func {
            setprop("/controls/lighting/landing-light", 1);
            setlistener("/controls/lighting/landing-light", func(n) { if (!n.getValue()) n.setValue(1); }, 0, 0);
        };
        var t4 = maketimer(5, hold);
        t4.singleShot = 1;
        t4.start();
        var t3 = maketimer(6, func {
            var sw = props.globals.getNode("/controls/lighting/landing-light") != nil ? "/controls/lighting/landing-light" : "/controls/lighting/landing-lights";
            setprop(sw, 1);
            var show = func(p) { var v = getprop(p); v == nil ? "none" : v ~ "" };
            logprint(LOG_ALERT, sprintf("wildlife-probe: landing light on (%s = %s), sun %.1f deg, volts %s, output %s / %s, master %s, battery %s",
                sw, show(sw), 90 - (getprop("/sim/time/sun-angle-rad") or 0) * 57.29578, show("/systems/electrical/volts"),
                show("/systems/electrical/outputs/landing-light"), show("/systems/electrical/outputs/landing-lights"),
                show("/controls/switches/master-bat"), show("/controls/electric/battery-switch")));
        });
        t3.singleShot = 1;
        t3.start();
    }
    logprint(LOG_ALERT, "wildlife-probe: ready");
};
