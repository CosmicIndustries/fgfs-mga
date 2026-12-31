# mga-wildlife: birds, midge swarms, dragonflies, deer, coyotes and frogs around your aircraft, with insect splats on the
# windshield (fgfs-mga, GPL-2.0-or-later), 2026-12-17. Wildlife menu: density sliders, Clean windshield.
# See README.md. Contacts are published under /sim/mga-wildlife/strike and /sim/mga-wildlife/insects.
var main = func(addon) {
    var base = addon.basePath;
    var ns = "mgaWildlife";
    io.load_nasal(base ~ "/Nasal/kernel.nas", ns ~ "_kernel");
    io.load_nasal(base ~ "/Nasal/activity.nas", ns ~ "_activity");
    io.load_nasal(base ~ "/Nasal/splats.nas", ns ~ "_splats");
    globals[ns] = { kernel: globals[ns ~ "_kernel"], activity: globals[ns ~ "_activity"],
                    splats: globals[ns ~ "_splats"] };
    io.load_nasal(base ~ "/Nasal/wildlife.nas", ns);
    io.load_nasal(base ~ "/Nasal/ground.nas", ns ~ "_ground");
    mgaWildlife.ground = globals[ns ~ "_ground"];
    mgaWildlife.ground.init(mgaWildlife);
    io.load_nasal(base ~ "/Nasal/soaring.nas", ns ~ "_soaring");
    mgaWildlife.soaring = globals[ns ~ "_soaring"];
    mgaWildlife.soaring.init(mgaWildlife);
    io.load_nasal(base ~ "/Nasal/marine.nas", ns ~ "_marine");
    mgaWildlife.marine = globals[ns ~ "_marine"];
    mgaWildlife.marine.init(mgaWildlife);
    io.load_nasal(base ~ "/Nasal/santa.nas", ns ~ "_santa");
    mgaWildlife.santa = globals[ns ~ "_santa"];
    mgaWildlife.santa.init(mgaWildlife);
    var n = props.globals.getNode("/sim/mga-wildlife", 1);
    foreach (var k; [["enabled", 1], ["bird-density", 1.0], ["bug-density", 1.0], ["announce-strikes", 1], ["ground-density", 1.0], ["sea-density", 1.0]])
        if (n.getNode(k[0]) == nil or n.getValue(k[0]) == nil) n.setValue(k[0], k[1]);
    mgaWildlife.splats.init();
    var t = maketimer(0, func mgaWildlife.splats.update(getprop("/sim/time/delta-realtime-sec") or 0));
    t.start();
    mgaWildlife.start(base);
    print("mga-wildlife: ready (Wildlife menu)");   # print, not logprint(LOG_INFO): FlightGear hides INFO at its default log level
};
