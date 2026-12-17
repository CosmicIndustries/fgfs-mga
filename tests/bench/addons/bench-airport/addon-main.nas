# bench-airport: test-only add-on for the cloud FlightGear test bench (fgfs-mga, GPL-2.0-or-later).
# Once the sim is ready, reads what FlightGear itself made of the start airport and writes it to
# $FG_HOME/Export/bench/<run>-airport.xml, then quits: the start position and heading, the parking
# spots FlightGear loaded from the ground network, and the radio stations. It changes nothing.
var main = func(addon) {
    # add-ons must use maketimer(), not settimer()
    var later = func(sec, fn) { var t = maketimer(sec, fn); t.singleShot = 1; t.start(); return t; };
    var B = props.globals.getNode("/sim/bench", 1);
    var R = B.getNode("airport", 1);
    var done = 0;
    var check = func {
        if (done) return;
        done = 1;
        var icao = getprop("/sim/presets/airport-id") or "";
        R.setValue("airport", icao);
        R.setValue("parkpos", getprop("/sim/presets/parkpos") or "");
        R.setDoubleValue("lat", getprop("/position/latitude-deg"));
        R.setDoubleValue("lon", getprop("/position/longitude-deg"));
        R.setDoubleValue("heading", getprop("/orientation/heading-deg"));
        var apt = airportinfo(icao);
        if (apt == nil) { R.setValue("error", "no airport " ~ icao); }
        else {
            R.setValue("name", apt.name);
            var spots = call(func apt.parking(), [], nil, nil, var err = []);
            if (size(err)) R.setValue("parking-error", err[0]);
            elsif (spots != nil) {
                R.setIntValue("parking-count", size(spots));
                foreach (var s; spots) {
                    var n = R.addChild("spot");
                    n.setValue("name", typeof(s) == "hash" ? s.name : s);
                }
            }
            var comms = call(func apt.comms(), [], nil, nil, var err2 = []);
            if (!size(err2) and comms != nil) {
                foreach (var c; comms) {
                    var n = R.addChild("comm");
                    n.setValue("ident", c.ident);
                    n.setDoubleValue("frequency", c.frequency);
                }
            }
            foreach (var rw; keys(apt.runways)) R.addChild("runway").setValue(rw);
        }
        var name = B.getValue("run-name") or "airport";
        io.write_properties(getprop("/sim/fg-home") ~ "/Export/bench/" ~ name ~ "-airport.xml", R);
        print("bench-airport: wrote " ~ name ~ "-airport.xml");
        fgcommand("exit");
    };
    setlistener("/sim/signals/fdm-initialized", func(v) {
        if (v.getBoolValue()) later(3, check);
    }, 1, 0);
    later(600, func { if (!done) { R.setValue("error", "sim never got ready"); check(); } });
}
