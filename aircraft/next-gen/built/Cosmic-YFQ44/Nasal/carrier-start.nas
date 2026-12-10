# Carrier start (Cosmic Industries). FlightGear trims a JSBSim jet on the deck while the carrier's deck is
# not yet in the ground cache, which leaves the jet nose-high on the catapult. Once the deck is there, trim
# again on the ground so the jet sits level on all three wheels.
setlistener("/sim/signals/fdm-initialized", func(n) {
    if (!n.getBoolValue()) return;
    var c = getprop("/sim/presets/carrier");
    if (c == nil or c == "" or !getprop("/sim/presets/onground")) return;
    # Wait 2 s: a trim asked for sooner, while the deck is still loading, fails and stops the flight model.
    # Trim only if the jet is not already sitting level on all three wheels.
    settimer(func {
        var level = math.abs(getprop("/orientation/pitch-deg") or 0) < 3 and math.abs(getprop("/orientation/roll-deg") or 0) < 3;
        if (level and getprop("/fdm/jsbsim/gear/unit[0]/WOW") and getprop("/fdm/jsbsim/gear/unit[1]/WOW")) return;
        setprop("/fdm/jsbsim/simulation/do_simple_trim", 2);
    }, 2);
}, 0, 0);
