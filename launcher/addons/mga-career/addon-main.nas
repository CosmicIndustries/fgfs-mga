# mga-career: career mode for fgfs-mga. Pay for graded lessons, rental by the Hobbs, savings toward
# a hangar and a house at your home field, and missions (the Bigfoot photo hunt, the fish passage survey). GPL-2.0-or-later.
#
# Loads Nasal/core.nas, career.nas, irs.nas, bigfoot.nas, fishway.nas, ag.nas, release.nas, progress.nas and window.nas into the mgaCareer namespace.
# Career menu; Ctrl-Q shows the career window; Ctrl-O takes a photo on a photo mission.
# Start a career at launch with --prop:/sim/mga-career/autostart=1 (fgfs-mga --career).
# The add-on only reads the aircraft's properties; it places its own models (Bigfoot, the
# buildings you buy).

var main = func(addon) {
    var ns = "mgaCareer";
    foreach (var f; ["core.nas", "career.nas", "irs.nas", "bigfoot.nas", "fishway.nas", "ag.nas", "release.nas", "progress.nas", "window.nas"]) {
        var err = [];
        call(io.load_nasal, [addon.basePath ~ "/Nasal/" ~ f, ns], nil, nil, err);
        if (size(err)) {
            logprint(LOG_ALERT, "mga-career: could not load ", f, ": ", err[0]);
            return;
        }
    }
    var m = globals[ns];
    var err = [];
    call(m.init, [addon.basePath], nil, nil, err);
    if (size(err)) logprint(LOG_ALERT, "mga-career: start-up failed: ", err[0], " at ", err[1] or "?", ":", err[2] or "?");
    # menu and key actions go through here so a failure is logged instead of lost
    m.act = func(f, args...) {
        var e = [];
        var r = call(f, args, nil, nil, e);
        if (size(e)) logprint(LOG_ALERT, "mga-career: ", e[0], " at ", e[1] or "?", ":", e[2] or "?");
        return r;
    };
    # FlightGear 2024's add-on loader turns settimer() in this file into a no-op, so a one-shot maketimer
    var autoTimer = maketimer(5, func {
        if (getprop("/sim/mga-career/bigfoot/autostart")) m.act(m.start);
        if (getprop("/sim/mga-career/fishway/autostart")) m.act(m.fwStart);
    });
    autoTimer.singleShot = 1;
    if (getprop("/sim/signals/fdm-initialized")) autoTimer.start();
    else {
        var l = setlistener("/sim/signals/fdm-initialized", func(n) {
            if (n.getBoolValue()) { removelistener(l); autoTimer.start(); }
        }, 0, 0);
    }
};
