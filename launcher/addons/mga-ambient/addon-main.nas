# mga-ambient: real background sound that follows the sim's weather, time, season and place
# (fgfs-mga, GPL-2.0-or-later), 2026-12-24. World > Ambient sound. See README.md.
var main = func(addon) {
    var base = addon.basePath;
    io.load_nasal(base ~ "/Nasal/model.nas", "mgaAmbient_model");
    io.load_nasal(base ~ "/Nasal/ambient.nas", "mgaAmbient");
    var n = props.globals.getNode("/sim/mga-ambient", 1);
    foreach (var k; [["enabled", 1], ["trim-db", 0.0], ["cabin-open", 0], ["solo", "all layers"]])
        if (n.getNode(k[0]) == nil or n.getValue(k[0]) == nil) n.setValue(k[0], k[1]);
    # Your level and the on/off switch are kept between flights (FlightGear saves them in its autosave file).
    foreach (var k; ["trim-db", "enabled"]) n.getNode(k).setAttribute("userarchive", 1);
    mgaAmbient.start(base);
};
