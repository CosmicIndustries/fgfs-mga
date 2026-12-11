# Carrier start and carrier demos (Cosmic Industries).
#
# Start: FlightGear trims a JSBSim jet on the deck while the carrier's deck is not yet in the ground cache, which
# leaves the jet nose-high on the catapult. Once the deck is there, trim again on the ground so the jet sits
# level on all three wheels.
#
# Demos, chosen with --prop:/sim/cosmic/demo=catapult|trap (fgfs-mga demo catapult|trap) or the Cosmic menu:
#   catapult  launch bar down, run up to full power on the holdback, shot, climb out hands-off to 1,500 ft
#   trap      automatic carrier landing in the jet's approach mode (like ACLS mode I): lands at 30% fuel,
#             leads the ship onto the angled deck, aims the hook between the 2 and 3 wires, full power at
#             touchdown as the Navy does, idle once the wire has the jet. A bolter goes around.
# Nimitz numbers come from the FlightGear model: wire 3 at 139.75 m aft of the ship's origin, wire 2 at 151.75 m,
# angled deck 7.7 deg to port (the line through the wire centres), deck 20.1 m above the origin.

var say = func(m) { setprop("/sim/messages/copilot", m); print("Cosmic carrier: ", m); };
var cp = "/ai/models/carrier";
var on_carrier = func { var c = getprop("/sim/presets/carrier"); return c != nil and c != ""; };
var setthr = func(v) { for (var i = 0; i < 4; i += 1) setprop("/controls/engines/engine[" ~ i ~ "]/throttle", v); };

var retrim = func {
    # A trim asked for while the deck is still loading fails and stops the flight model (0.25 s and 0.5 s after
    # start froze FlightGear; 2 s and 2.5 s worked). Look from 1.75 s on and trim once JSBSim's own main wheels
    # touch the deck, unless the jet is already level on all three wheels. Gives up after 10 s.
    var tries = 0;
    var t = maketimer(0.25, func {
        tries += 1;
        if (tries > 32) { t.stop(); return; }
        if (!getprop("/fdm/jsbsim/gear/unit[1]/WOW") or !getprop("/fdm/jsbsim/gear/unit[2]/WOW")) return;
        t.stop();
        var level = math.abs(getprop("/orientation/pitch-deg") or 0) < 3 and math.abs(getprop("/orientation/roll-deg") or 0) < 3;
        if (level and getprop("/fdm/jsbsim/gear/unit[0]/WOW")) return;
        setprop("/fdm/jsbsim/simulation/do_simple_trim", 2);
    });
    settimer(func t.start(), 1.75);
};

# ---- catapult demo ----
var climb = nil;
var climb_out = func {
    # hands-off climb-out after the shot: 8 deg flight path, wings level, gear and flaps up, 300 kt; hand back at 1,500 ft
    setprop("/fdm/jsbsim/ap/at-engage", 0); setprop("/fdm/jsbsim/ap/roll-cmd-deg", 0); setprop("/fdm/jsbsim/ap/glide-engage", 0);
    setprop("/fdm/jsbsim/ap/gamma-cmd-deg", 8); setprop("/fdm/jsbsim/ap/approach-engage", 1);
    # rotate briskly off the bow (8 deg/s, like a hands-off launch), then back to the gentle approach-mode rate
    setprop("/fdm/jsbsim/ap/q-max-rad_sec", 0.14); settimer(func setprop("/fdm/jsbsim/ap/q-max-rad_sec", 0.0698), 4);
    settimer(func setprop("/controls/gear/gear-down", 0), 3);
    settimer(func setprop("/controls/flight/flaps", 0), 6);
    climb = maketimer(0.5, func {
        # full power until about 280 kt, then hold about 300 kt in the climb, as a pilot would
        var ias = getprop("/velocities/airspeed-kt") or 0;
        setthr(math.max(0.3, math.min(1.0, 0.6 + 0.02 * (300 - ias))));
        if ((getprop("/position/altitude-agl-ft") or 0) < 1500) return;
        climb.stop(); setprop("/fdm/jsbsim/ap/approach-engage", 0); setprop("/fdm/jsbsim/ap/at-engage", 1);
        say(sprintf("1,500 ft, %.0f kt: you have the jet.", ias));
    });
    climb.start();
};
# The catapult crew sets each shot for the jet's weight, its thrust and the wind over the deck, so it leaves the
# bow at its end airspeed (rotation speed plus 15 kt), never more than a C-13-1 gives: 80,000 lb to 140 kt.
var set_shot = func {
    var ve = getprop("/fdm/jsbsim/systems/catapult/end-airspeed-kt") or 0; if (ve <= 0) return;
    var wod = math.max(0, getprop("/velocities/airspeed-kt") or 0);         # on the catapult, airspeed is the wind over the deck
    var w = getprop("/fdm/jsbsim/inertia/weight-lbs") or 0;
    var thrust = math.max(0, getprop("/fdm/jsbsim/forces/fbx-prop-lbs") or 0);
    var v = math.max(0, ve - wod) * 1.68781; var stroke = getprop("/fdm/jsbsim/systems/catapult/stroke-max-ft") or 309.73;
    var c13 = 80000 / 32.174 * (140 * 1.68781) * (140 * 1.68781) / (2 * stroke);
    var f = math.max(0, math.min(c13, w / 32.174 * v * v / (2 * stroke) - 0.9 * thrust));
    setprop("/fdm/jsbsim/systems/catapult/force-lbs", f);
    say(sprintf("Shot set for %.0f kt over the deck: %.0f kt end airspeed.", wod, ve));
};
# The shooter fires only once the pilot is at full power: a jet at idle would leave the bow far too slow.
setlistener("/controls/gear/catapult-launch-cmd", func(n) {
    if (!n.getBoolValue() or !on_carrier()) return;
    var thr = 0;
    for (var i = 0; i < 4; i += 1) thr = math.max(thr, getprop("/controls/engines/engine[" ~ i ~ "]/throttle") or 0);
    if (thr < 0.9) { setprop("/controls/gear/catapult-launch-cmd", 0); say("Shooter holds the launch: full power first."); return; }
    set_shot();
}, 0, 0);

var demo_catapult = func {
    if (!getprop("/fdm/jsbsim/gear/unit[0]/WOW")) { say("Catapult demo: start on a catapult (--parkpos=cat-1)."); return; }
    setprop("/controls/gear/brake-parking", 0); setprop("/controls/flight/flaps", 1);
    setprop("/controls/gear/launchbar", 1); say("Launch bar down, taking tension on the holdback.");
    settimer(func { setthr(1.0); say("Full power. Wipe out the controls."); }, 3);
    settimer(func { setprop("/controls/gear/catapult-launch-cmd", 1); say("Shoot!"); }, 10);   # engines and burner at full by now
    settimer(func { setprop("/controls/gear/catapult-launch-cmd", 0); setprop("/controls/gear/launchbar", 0); }, 10.5);
    # once all the wheels leave the deck after the shot, fly the climb-out (the launch bar's fired latch
    # resets when the bar comes up at 10.5 s, before the end of the stroke, so it can't be the trigger)
    var w = maketimer(0.05, func {
        if (getprop("/fdm/jsbsim/gear/unit[0]/WOW") or getprop("/fdm/jsbsim/gear/unit[1]/WOW") or getprop("/fdm/jsbsim/gear/unit[2]/WOW")) return;
        w.stop(); climb_out();
    });
    settimer(func w.start(), 10.2);
};

# ---- automatic carrier landing ----
var ad = -7.7;
var wires = [163.15, 151.75, 139.75, 127.9];
var demo_trap = func {
    if (getprop("/fdm/jsbsim/gear/unit[1]/WOW")) { say("Carrier landing: start in the air behind the ship (--carrier-position=FLOLS --in-air)."); return; }
    for (var i = 0; i < 8; i += 1) {
        # FlightGear copies /consumables into JSBSim's tanks, so set the fuel there
        var c = getprop("/consumables/fuel/tank[" ~ i ~ "]/level-lbs");
        if (c != nil) setprop("/consumables/fuel/tank[" ~ i ~ "]/level-lbs", c * 0.3);
    }
    setprop("/controls/gear/tailhook", 1); setprop("/controls/gear/gear-down", 1); setprop("/controls/flight/flaps", 1);
    setprop("/fdm/jsbsim/ap/at-engage", 1); setprop("/fdm/jsbsim/ap/approach-engage", 1);
    say("Hook down, gear down, flaps. Approach mode coupled; landing at 30% fuel.");
    var hookx = (getprop("/fdm/jsbsim/systems/hook/tailhook-offset-x-in") or 660) * 0.0254;
    var hookz = (getprop("/fdm/jsbsim/systems/hook/tailhook-offset-z-in") or -24) * 0.0254;
    var hookl = getprop("/fdm/jsbsim/systems/hook/tailhook-length-ft") or 7;
    var td = 0; var caught = 0; var t_td = 0; var bolter = 0;
    var fly = maketimer(0.05, func {
        var cl = geo.Coord.new().set_latlon(getprop(cp ~ "/position/latitude-deg"), getprop(cp ~ "/position/longitude-deg"));
        var ch = getprop(cp ~ "/orientation/true-heading-deg"); var lh = ch + ad;
        var deck = (getprop(cp ~ "/position/altitude-ft") or 0) + 20.1 * 3.28084;
        var aimw = geo.Coord.new(cl); aimw.apply_course_distance(ch + 180, 145.75); aimw.apply_course_distance(ch + 90, -4.0);
        var aim = geo.Coord.new(aimw); aim.apply_course_distance(lh, hookx);     # nose position when the hook is on the aim point
        var a = geo.aircraft_position();
        var dist = a.distance_to(aim); var brg = a.course_to(aim) - lh;
        while (brg > 180) brg -= 360; while (brg < -180) brg += 360;
        var D = dist * math.cos(brg * D2R); var e = dist * math.sin(brg * D2R);
        var vs = getprop(cp ~ "/velocities/speed-kts") or 0; var vg = math.max(60, getprop("/velocities/groundspeed-kt") or 140);
        var wow = getprop("/fdm/jsbsim/gear/unit[1]/WOW") or getprop("/fdm/jsbsim/gear/unit[2]/WOW") or getprop("/fdm/jsbsim/gear/unit[0]/WOW");
        var wire = getprop("/fdm/jsbsim/systems/hook/arrestor-wire-engaged-hook") or 0;
        var rel = (getprop("/velocities/groundspeed-kt") or 0) - vs;
        if (!td and wow) { td = 1; t_td = getprop("/sim/time/elapsed-sec"); setprop("/fdm/jsbsim/ap/approach-engage", 0); setprop("/fdm/jsbsim/ap/glide-engage", 0); setthr(1.0); }
        if (td) {
            if (wire > 0 and !caught) {
                caught = 1;
                var ca = cl.distance_to(a) * math.cos((cl.course_to(a) - ch) * D2R);
                var hx = -ca + hookx * math.cos(ad * D2R); var best = 0;
                for (var i = 1; i < 4; i += 1) if (math.abs(hx - wires[i]) < math.abs(hx - wires[best])) best = i;
                say(sprintf("Trap: %d-wire, engaged at %.0f kt over the deck.", best + 1, rel));
            }
            if (caught) { if (rel < 40) { setthr(0); setprop("/controls/gear/brake-parking", 1); setprop("/controls/gear/tailhook", 0); } return; }
            if (!bolter and !wow and getprop("/sim/time/elapsed-sec") - t_td > 1.5) {
                bolter = 1; say("Bolter! Full power, climbing away."); setprop("/controls/gear/tailhook", 1); climb_out();
            }
            return;
        }
        # the hook tip, not the nose, flies the glide slope down to the deck at the aim point
        # at the on-speed pitch, not the live pitch: a live pitch would feed back (nose up, target up, nose up more)
        var th = math.max(0, (getprop("/fdm/jsbsim/ap/alpha-cmd-deg") or 8) - 3.0) * D2R;
        var hb = (-hookz + hookx * math.sin(th)) * 3.28084 + 0.85 * hookl;
        var h = getprop("/position/altitude-ft"); var hdes = deck + hb + D * 3.28084 * math.tan(3.5 * D2R);
        # 3.5 deg to the deck, which steams away: a shallower path through the air
        var g0 = math.atan(math.tan(3.5 * D2R) * (vg - vs * math.cos(ad * D2R)) / vg) * R2D;
        setprop("/fdm/jsbsim/ap/gamma-cmd-deg", -g0);
        # the height loop runs in the flight controls: hand it the glide-slope height (in its own frame) and its rate
        setprop("/fdm/jsbsim/ap/glide-ref-ft", (getprop("/fdm/jsbsim/position/h-sl-ft") or h) + hdes - h);
        setprop("/fdm/jsbsim/ap/glide-rate-fps", -(vg - vs * math.cos(ad * D2R)) * 1.68781 * math.tan(3.5 * D2R));
        setprop("/fdm/jsbsim/ap/glide-ref-time-sec", getprop("/fdm/jsbsim/simulation/sim-time-sec") or 0);
        setprop("/fdm/jsbsim/ap/glide-engage", 1);
        setprop("/sim/cosmic/trap/range-m", D); setprop("/sim/cosmic/trap/glide-error-ft", hdes - h);
        var lead = math.asin(math.min(0.5, vs * math.sin(-ad * D2R) / vg)) * R2D;      # lead the ship like a duck hunter
        var tcmd = lh + lead + math.max(-8, math.min(8, e * 0.15));
        var trk = getprop("/orientation/track-deg") or getprop("/orientation/heading-deg");
        var te = tcmd - trk; while (te > 180) te -= 360; while (te < -180) te += 360;
        setprop("/fdm/jsbsim/ap/roll-cmd-deg", math.max(-20, math.min(20, te * 4.0)));
    });
    fly.start();
};

# ---- carrier start, no demo (fgfs-mga carrier JET [deck], fgfs-mga JET --carrier, or the launcher's Location page) ----
# The ship does what a real carrier does for flight ops: on deck it steams into the real wind for about 25 kt over
# the deck (FlightGear's own launch course); for an approach in the air it takes the recovery course. On a
# catapult the launch bar goes down onto the shuttle. Nothing else is automatic: the pilot flies from here.
var where = func {   # the ship's area as fgfs-mga gave it (mga-carrier-live add-on), if any
    var s = getprop("/sim/cosmic/carrier-live/source");
    return (s == nil or s == "") ? "" : " Ship in the " ~ s ~ " (a rough area).";
};
var free_start = func {
    var name = getprop("/sim/presets/carrier"); var ground = getprop("/sim/presets/onground");
    var ship = nil;
    foreach (var c; props.globals.getNode("/ai/models", 1).getChildren("carrier"))
        if (c.getValue("name") == name) ship = c;
    if (ship != nil) {
        ship.setValue(ground ? "controls/turn-to-launch-hdg" : "controls/turn-to-recovery-hdg", 1);
        var wd = getprop("/environment/config/boundary/entry[0]/wind-from-heading-deg") or 0;
        var ws = getprop("/environment/config/boundary/entry[0]/wind-speed-kt") or 0;
        print(sprintf("Cosmic carrier: %s, wind %03d at %.0f kt, ship on its %s course", name, wd, ws, ground ? "launch" : "recovery"));
    }
    if (!ground) return;
    var pp = getprop("/sim/presets/parkpos") or "";
    if (left(pp, 3) == "cat") {
        settimer(func {
            setprop("/controls/gear/brake-parking", 0); setprop("/controls/gear/launchbar", 1);
            say("On " ~ pp ~ " with the launch bar on the shuttle. Flaps down, full power, then hold C to fire." ~ where());
        }, 5);
    } else {
        settimer(func say("Parked on deck. Taxi to a catapult, L puts the launch bar down, hold C to fire." ~ where()), 5);
    }
};

var demo = func(which) {
    if (!on_carrier()) { say("Carrier demos need a carrier start (fgfs-mga demo catapult|trap)."); return; }
    if (which == "catapult") demo_catapult(); elsif (which == "trap") demo_trap();
};

setlistener("/sim/signals/fdm-initialized", func(n) {
    if (!n.getBoolValue() or !on_carrier()) return;
    if (getprop("/sim/presets/onground")) retrim();
    var d = getprop("/sim/cosmic/demo") or "";
    if (d == "catapult") settimer(func demo("catapult"), 5);
    if (d == "trap") settimer(func demo("trap"), 1);
    if (d == "") settimer(free_start, 1);
}, 0, 0);
