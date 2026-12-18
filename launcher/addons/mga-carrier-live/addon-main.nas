# mga-carrier-live: the Nimitz in the area USNI News last reported. The work is done before the flight by
# carrier-live.py (fgfs-mga runs it); fgfs-mga passes the area as /sim/cosmic/carrier-live/source, which the
# carrier jets put in their start message.
#
# Carrier start check (any aircraft): FlightGear gives the ship's 3D model 60 s to load before it places the
# aircraft on the deck. When the model is slower than that (a heavy aircraft on a slow computer), FlightGear
# starts the aircraft at the ship's position at sea level, inside the hull. This check looks once, right after
# the start: if a deck start (catapult or parking spot) came up below the deck, it asks FlightGear to place
# the aircraft again, which puts it on the deck once the ship is loaded. It runs once per flight and stops as
# soon as the aircraft is seen on the deck, so it never moves an aircraft that has already flown.
var DECK_MIN_FT = 30;   # (test knob: /sim/cosmic/carrier-live/deck-min-ft) the Nimitz's flight deck is about 65 ft above the sea; anything under 30 ft is in the water
var deck_check = {armed: 1, done: 0, timer: nil};

var check_carrier_start = func {
    if (!deck_check.armed) return;
    deck_check.armed = 0;   # one look per start
    var c = getprop("/sim/presets/carrier") or "";
    if (c == "") return;
    var cp = string.lc(getprop("/sim/presets/carrier-position") or "");
    if (cp == "flols" or cp == "abeam" or getprop("/sim/presets/onground") == 0) return;
    var alt = getprop("/position/altitude-ft");
    var min = getprop("/sim/cosmic/carrier-live/deck-min-ft") or DECK_MIN_FT;
    if (alt == nil or alt >= min) return;   # on the deck: nothing to do
    if (deck_check.done) {
        print("mga-carrier-live: the aircraft is still below the deck of ", c, " after a second placement; leaving it");
        return;
    }
    deck_check.done = 1;
    print(sprintf("mga-carrier-live: carrier start came up at %.0f ft, below the deck of %s; placing the aircraft again", alt, c));
    setprop("/sim/messages/copilot", "The ship was still loading, so you started below the deck. Placing you on the deck again.");
    fgcommand("reposition");
};

var main = func(addon) {
    var s = getprop("/sim/cosmic/carrier-live/source");
    print("mga-carrier-live: ", (s == nil or s == "") ? "no live carrier this flight" : "USS Nimitz in the " ~ s);
    # startup = 1: add-ons can load after the first start has already signalled, so look at the current value too
    setlistener("/sim/signals/fdm-initialized", func(n) {
        if (!n.getBoolValue()) return;
        deck_check.armed = 1;
        # a kept maketimer in real seconds: the check runs even while the sim is paused
        if (deck_check.timer == nil) {
            deck_check.timer = maketimer(2, check_carrier_start);
            deck_check.timer.singleShot = 1;
            deck_check.timer.simulatedTime = 0;
        }
        deck_check.timer.restart(2);
    }, 1, 0);
};
