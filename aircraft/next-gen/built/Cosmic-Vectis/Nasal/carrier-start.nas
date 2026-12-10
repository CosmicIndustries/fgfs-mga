# Carrier start (Cosmic Industries). FlightGear trims a JSBSim jet on the deck while the carrier's deck is
# not yet in the ground cache, which leaves the jet nose-high on the catapult. Once the deck is there, trim
# again on the ground so the jet sits level on all three wheels.
setlistener("/sim/signals/fdm-initialized", func(n) {
    if (!n.getBoolValue()) return;
    var c = getprop("/sim/presets/carrier");
    if (c == nil or c == "" or !getprop("/sim/presets/onground")) return;
    # A trim asked for while the deck is still loading fails and stops the flight model (a trim 0.25 s and
    # 0.5 s after start froze FlightGear; 2 s and 2.5 s worked). So start looking 2 s after start, and trim
    # once JSBSim's own main wheels touch the deck, unless the jet is already level on all three wheels.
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
}, 0, 0);
