# mga-fdlas: FDLAS recorder and landing monitor for FlightGear. GPL-2.0-or-later.
#
# Loads Nasal/recorder.nas, live.nas and monitor.nas into the mgaFdlas namespace, picks the
# aircraft profile from config/aircraft, and samples the property tree once per frame (at most
# /sim/fdlas/rate-hz times a second). The add-on only reads the aircraft's properties.

var main = func(addon) {
    var ns = "mgaFdlas";
    foreach (var f; ["recorder.nas", "live.nas", "monitor.nas"]) {
        var err = [];
        call(io.load_nasal, [addon.basePath ~ "/Nasal/" ~ f, ns], nil, nil, err);
        if (size(err)) {
            logprint(LOG_ALERT, "mga-fdlas: could not load ", f, ": ", err[0]);
            return;
        }
    }
    var m = globals[ns];
    m.profile = m.pickProfile(addon.basePath);
    m.fdlasN.setValue("profile-used", m.profile.key);
    m.resetPeaks = func { m.live.resetPeaks(); };
    m.newFile = func { if (m.recordingOn()) m.openFile(); };
    m.toggleRecording = func {
        var on = !m.recordingOn();
        m.fdlasN.setBoolValue("recording", on);
        if (!on) m.closeFile();
        gui.popupTip(on ? "FDLAS recording" : "FDLAS recording paused", 2);
    };

    m.frameTimer = maketimer(0, func {
        var err = [];
        call(m.onFrame, [], nil, nil, err);
        if (size(err)) {
            m.frameTimer.stop();
            logprint(LOG_ALERT, "mga-fdlas: recorder stopped: ", err[0], " at ", err[1] or "?", ":", err[2] or "?");
            m.closeFile();
        }
    });
    var start = func {
        if (m.frameTimer.isRunning) return;
        m.frameTimer.start();
        logprint(LOG_INFO, "mga-fdlas: profile ", m.profile.key, " (", m.profile.name, ") for ",
                 getprop("/sim/aircraft") or "?", "; Ctrl-L shows the landing monitor");
    };
    if (getprop("/sim/signals/fdm-initialized")) start();
    setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) start(); }, 0, 0);
    setlistener("/sim/signals/exit", func { m.closeFile(); }, 0, 0);
};
