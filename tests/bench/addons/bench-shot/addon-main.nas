# bench-shot: test-only add-on for the cloud FlightGear test bench (fgfs-mga, GPL-2.0-or-later).
# Freezes the sim once it is ready, waits /sim/bench/shot-wait-s (default 40 s) for scenery and
# objects to load, saves one screenshot to $FG_HOME/Export/bench/ and quits. It changes nothing else.
var main = func(addon) {
    # add-ons must use maketimer(), not settimer()
    var later = func(sec, fn) { var t = maketimer(sec, fn); t.singleShot = 1; t.start(); return t; };
    var B = props.globals.getNode("/sim/bench", 1);
    var started = 0;
    setlistener("/sim/signals/fdm-initialized", func(v) {
        if (!v.getBoolValue() or started) return;
        started = 1;
        setprop("/sim/freeze/clock", 1);
        setprop("/sim/freeze/master", 1);
        setprop("/sim/paths/screenshot-dir", getprop("/sim/fg-home") ~ "/Export/bench");
        later(num(B.getValue("shot-wait-s") or 40) or 40, func {
            fgcommand("screen-capture");
            print("bench-shot: screenshot taken");
            later(5, func fgcommand("exit"));
        });
    }, 1, 0);
}
