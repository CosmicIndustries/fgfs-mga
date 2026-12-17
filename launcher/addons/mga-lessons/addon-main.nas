# mga-lessons: scored training lessons for FlightGear (fgfs-mga). GPL-2.0-or-later.
#
# Loads Nasal/score.nas, engine.nas and coach.nas into the mgaLessons namespace and reads the
# lesson files. Start a lesson from the Lessons menu, with Ctrl-D, by setting
# /sim/mga-lessons/start to a lesson id, or at launch with --prop:/sim/mga-lessons/autostart=<id>
# (fgfs-mga --lesson <id>). The add-on only reads the aircraft's properties.

var main = func(addon) {
    var ns = "mgaLessons";
    foreach (var f; ["score.nas", "engine.nas", "coach.nas"]) {
        var err = [];
        call(io.load_nasal, [addon.basePath ~ "/Nasal/" ~ f, ns], nil, nil, err);
        if (size(err)) {
            logprint(LOG_ALERT, "mga-lessons: could not load ", f, ": ", err[0]);
            return;
        }
    }
    var m = globals[ns];
    m.loadLessons(addon.basePath);
    m.reload = func { m.loadLessons(addon.basePath); gui.popupTip(sprintf("%d lessons", size(m.order)), 2); };
    m.startById = func(id) { m.lastResult = nil; m.start(id); m.show(); };
    m.stopLesson = func { m.stop("stopped by pilot"); };
    logprint(LOG_INFO, "mga-lessons: ", size(m.order), " lessons (", m.join(", ", m.order), "); Ctrl-D shows the coach");

    setlistener("/sim/mga-lessons/start", func(n) {
        var id = n.getValue() or "";
        if (id != "") { n.setValue(""); m.startById(id); }
    }, 0, 0);
    var auto = func {
        var id = getprop("/sim/mga-lessons/autostart") or "";
        if (id != "") m.startById(id);
    };
    if (getprop("/sim/signals/fdm-initialized")) auto();
    else {
        var l = setlistener("/sim/signals/fdm-initialized", func(n) {
            if (n.getBoolValue()) { removelistener(l); settimer(auto, 2); }
        }, 0, 0);
    }
    setlistener("/sim/signals/exit", func { if (m.st != nil) m.stop("simulator closed"); }, 0, 0);
};
