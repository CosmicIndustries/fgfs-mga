# mga-wxradar: airborne weather radar on a Canvas screen (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
# Shows FlightGear's own rain and snow (live.nas) or an instructor's practice cells (solver.nas).
# Ctrl-Y or the Radar menu shows and hides it. See README.md.
var main = func(addon) {
    var base = addon.basePath;
    io.load_nasal(base ~ "/Nasal/solver.nas", "mgaWxRadar");
    io.load_nasal(base ~ "/Nasal/live.nas", "mgaWxRadar");
    io.load_nasal(base ~ "/Nasal/radar.nas", "mgaWxRadar");
    mgaWxRadar.init(base);
    logprint(LOG_INFO, "mga-wxradar: ready (Ctrl-Y)");
};
