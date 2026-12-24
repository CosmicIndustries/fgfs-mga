# fgfs-mga terrain probe: writes lat,lon,elev_m on a grid from FlightGear's loaded terrain (geodinfo),
# so generated scenery objects sit on the ground FlightGear draws. Does nothing unless
# /sim/terrain-probe/out is set. Properties (all under /sim/terrain-probe):
#   south west north east   grid box in degrees        step-deg   grid spacing (default 0.005, ~500 m)
#   out                     file name, written in $FG_HOME/Export/
#   timeout-s               give up waiting for scenery after this (default 300); missing points are nan
#   exit                    1 = quit FlightGear when done
# Result: /sim/terrain-probe/status = "done N points, M missing" (or "failed: ...").
var main = func(addon) {
    # add-ons must use maketimer(), not settimer()
    var later = func(sec, fn) { var t = maketimer(sec, fn); t.singleShot = 1; t.start(); return t; };
    var p = props.globals.getNode("/sim/terrain-probe", 1);
    var out = p.getValue("out");
    if (out == nil or out == "") return;
    var s = p.getValue("south"); var w = p.getValue("west");
    var n = p.getValue("north"); var e = p.getValue("east");
    var step = p.getValue("step-deg") or 0.005;
    var timeout = p.getValue("timeout-s") or 300;
    if (s == nil or w == nil or n == nil or e == nil or n <= s or e <= w or step <= 0) {
        p.setValue("status", "failed: set south, west, north and east");
        return;
    }
    var lats = []; var lons = [];
    var ni = math.round((n - s) / step); var nj = math.round((e - w) / step);
    for (var i = 0; i <= ni; i += 1) append(lats, s + (n - s) * i / ni);
    for (var j = 0; j <= nj; j += 1) append(lons, w + (e - w) * j / nj);
    var elev = {};
    var started = nil;
    var running = 0;
    var write = func(missing) {
        var path = getprop("/sim/fg-home") ~ "/Export/" ~ out;
        var f = io.open(path, "w");
        io.write(f, "lat,lon,elev_m\n");
        foreach (var a; lats) foreach (var o; lons) {
            var k = sprintf("%.7f,%.7f", a, o);
            var z = elev[k];
            io.write(f, k ~ "," ~ (z == nil ? "nan" : sprintf("%.3f", z)) ~ "\n");
        }
        io.close(f);
        p.setValue("status", sprintf("done %d points, %d missing", size(lats) * size(lons), missing));
        print("terrain-probe: wrote " ~ path ~ " (" ~ p.getValue("status") ~ ")");
        var ex = p.getValue("exit"); if (ex != nil and ex != 0 and ex != "false") fgcommand("exit");
    };
    var poll = func {
        if (started == nil) started = systime();
        var missing = 0;
        foreach (var a; lats) foreach (var o; lons) {
            var k = sprintf("%.7f,%.7f", a, o);
            if (elev[k] != nil) continue;
            var g = geodinfo(a, o);
            if (g == nil) missing += 1; else elev[k] = g[0];
        }
        p.setIntValue("missing", missing);
        if (missing == 0 or systime() - started > timeout) write(missing);
        else later(2, poll);
    };
    setlistener("/sim/signals/fdm-initialized", func(v) {
        if (v.getBoolValue() and !running) { running = 1; later(5, poll); }
    }, 1, 0);
}
