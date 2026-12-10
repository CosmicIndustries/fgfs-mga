# Carrier start (Cosmic Industries). FlightGear trims a JSBSim jet on the deck while the carrier's deck is
# not yet in the ground cache, which leaves the jet nose-high on the catapult. Once the deck is there, trim
# again on the ground so the jet sits level on all three wheels.
setlistener("/sim/signals/fdm-initialized", func(n) {
    if (!n.getBoolValue()) return;
    var c = getprop("/sim/presets/carrier");
    if (c == nil or c == "" or !getprop("/sim/presets/onground")) return;
    settimer(func setprop("/fdm/jsbsim/simulation/do_simple_trim", 2), 0.5);
}, 0, 0);
