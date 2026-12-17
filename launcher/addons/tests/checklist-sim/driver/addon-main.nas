# Test driver: sets the controls each case names, then checks the matching /sim/checklists
# item's condition. Reads cases from $FG_HOME/ckspec.xml. Logs "CKTEST PASS|FAIL ...".
var find_item = func(title, name, value) {
    foreach (var g; props.globals.getNode("/sim/checklists").getChildren("group"))
        foreach (var cl; g.getChildren("checklist")) {
            if (cl.getValue("title") != title) continue;
            foreach (var pg; cl.getChildren("page"))
                foreach (var it; pg.getChildren("item"))
                    if (it.getValue("name") == name and it.getValue("value") == value) return it;
        }
    return nil;
};
var show = func(v) { return v == nil ? "nil" : ("" ~ v); };
var run = func {
    var spec = io.read_properties(getprop("/sim/fg-home") ~ "/ckspec.xml");
    if (spec == nil) { logprint(LOG_ALERT, "CKTEST no spec"); return; }
    var cases = spec.getChildren("case");
    var i = 0; var pass = 0; var fail = 0; var skip = 0;
    var t = nil;
    var stage = 0;
    var step = func {
        if (i >= size(cases)) {
            t.stop();
            logprint(LOG_ALERT, sprintf("CKTEST DONE pass=%d fail=%d skip=%d", pass, fail, skip));
            setprop("/sim/cktest/done", 1);
            return;
        }
        var c = cases[i];
        if (stage == 0) {
            foreach (var s; c.getChildren("set")) setprop(s.getValue("p"), num(s.getValue("v")));
            stage = 1;
            return;
        }
        stage = 0; i += 1;
        var it = find_item(c.getValue("list"), c.getValue("item"), c.getValue("value"));
        if (it == nil or it.getNode("condition") == nil) { skip += 1; logprint(LOG_ALERT, "CKTEST SKIP ", c.getValue("list"), " / ", c.getValue("item"), " (untied at run time)"); return; }
        if (props.condition(it.getNode("condition"))) { pass += 1; }
        else {
            fail += 1;
            var got = [];
            foreach (var s; c.getChildren("set")) append(got, s.getValue("p") ~ "=" ~ show(getprop(s.getValue("p"))) ~ " (set " ~ s.getValue("v") ~ ")");
            logprint(LOG_ALERT, "CKTEST FAIL ", c.getValue("list"), " / ", c.getValue("item"), " .... ", c.getValue("value"), ": ", string.join(", ", got));
        }
    };
    t = maketimer(0.3, step);
    t.start();
};
var main = func(addon) {
    setlistener("/sim/signals/fdm-initialized", func(n) {
        if (!n.getBoolValue()) return;
        var t = maketimer(15, run); t.singleShot = 1; t.start();   # after mga-checklist's prune (10 s)
    }, 1, 0);
};
