# mga-ambient bench probe (test only, fgfs-mga, GPL-2.0-or-later): waits until scenery and mga-ambient are up,
# then (8 s later, once FlightGear's own sound fade-in is over): outside view 30 s, cockpit view 30 s, ambient
# off 15 s, 20 s more, quit. A 12 kHz marker plays at each step.
# Logs every 0.5 s to $FG_HOME/Export/ambient-probe.csv: t, phase, view, and each layer's queue volume.
var main = func(addon) {
    var marker_dir = getprop("/sim/ambient-probe/marker-dir") or "";
    var out = getprop("/sim/fg-home") ~ "/Export/ambient-probe.csv";
    var f = nil; var t0 = nil; var ready_t = nil; var phase = "wait";
    var layers = ["rain", "rain-heavy", "rain-cabin", "wind", "birds-song", "birds-calls", "insects-night",
                  "cicadas", "frogs", "traffic"];
    var mark = func(p) {
        phase = p;
        fgcommand("play-audio-sample", props.Node.new({ path: marker_dir, file: "marker.wav", volume: 1.0, queue: "instant" }));
        logprint(LOG_ALERT, "ambient-probe: " ~ p ~ " at " ~ sprintf("%.2f", systime() - t0));
    };
    var tick = func {
        var now = systime();
        if (t0 == nil) {
            if (!getprop("/sim/sceneryloaded") or find("layers loaded", getprop("/sim/mga-ambient/status") or "") < 0) return;
            if (ready_t == nil) ready_t = now;
            if (now - ready_t < 8) return;         # FlightGear fades its sound in over 5 s after the scenery loads
            t0 = now;
            f = io.open(out, "w");
            var head = "t,phase,internal"; foreach (var l; layers) head ~= "," ~ l; io.write(f, head ~ "\n");
            setprop("/sim/current-view/view-number", 1);
            setprop("/sim/mga-ambient/test/event-rate-scale", 300);   # dogs and voices often enough to see in 90 s
            mark("outside");
            return;
        }
        var t = now - t0;
        if (phase == "outside" and t >= 30) { setprop("/sim/current-view/view-number", 0); mark("cockpit"); }
        elsif (phase == "cockpit" and t >= 60) { setprop("/sim/mga-ambient/enabled", 0); mark("off"); }
        elsif (phase == "off" and t >= 75) { phase = "pad"; }
        elsif (phase == "pad" and t >= 95) {
            io.close(f); f = nil; phase = "done";
            logprint(LOG_ALERT, "ambient-probe: done; levels: " ~ (getprop("/sim/mga-ambient/now/text") or ""));
            fgcommand("exit"); return;
        }
        if (f != nil and math.mod(int(t * 20), 10) == 0) {
            var row = sprintf("%.2f,%s,%d", t, phase, getprop("/sim/current-view/internal") ? 1 : 0);
            foreach (var l; layers) row ~= sprintf(",%.6f", getprop("/sim/sound/mga-ambient-" ~ l ~ "-a/volume") or 0);
            io.write(f, row ~ "\n");
        }
    };
    var tm = maketimer(0.05, tick); tm.simulatedTime = 0; tm.start();
    var lt = maketimer(5, func { if (t0 != nil) {
        var e = props.globals.getNode("/sim/mga-ambient/env", 1);
        var t = "";
        foreach (var c; e.getChildren()) t ~= c.getName() ~ "=" ~ (c.getValue() == nil ? "nil" : c.getValue()) ~ " ";
        logprint(LOG_ALERT, "ambient-probe: ticks=" ~ (getprop("/sim/mga-ambient/ticks") or 0) ~ " env " ~ t ~ "sound-enabled=" ~ (getprop("/sim/sound/enabled") == nil ? "nil" : getprop("/sim/sound/enabled"))
                 ~ " environment-rain-norm=" ~ (getprop("/environment/rain-norm") or 0));
        logprint(LOG_ALERT, "ambient-probe: now " ~ (getprop("/sim/mga-ambient/now/text") or ""));
    } });
    lt.simulatedTime = 0; lt.start();
};
