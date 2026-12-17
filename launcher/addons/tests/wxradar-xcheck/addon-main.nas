# Test-only (fgfs-mga, GPL-2.0-or-later): runs mga-wxradar's solver on the cases that wxradar_xcheck.py wrote
# and prints every return, for comparison with aircraft/weather/radar.py.
var main = func(addon) {
  var run = func {
    var file = getprop("/test/xcheck-file");
    var n = io.read_properties(file);
    if (n == nil) { print("XCHK-ERROR cannot read " ~ file); return; }
    var cells = [];
    foreach (var c; n.getChildren("cell"))
      append(cells, {east: c.getValue("east"), north: c.getValue("north"), radius: c.getValue("radius"),
                     base: c.getValue("base"), top: c.getValue("top"), dbz: c.getValue("dbz"),
                     atten: c.getValue("atten"), hydro: c.getValue("hydro"), id: c.getValue("id")});
    var count = 0;
    foreach (var cs; n.getChildren("case")) {
      var cfg = {};
      foreach (var k; ["own_alt_m", "heading_deg", "az_offset_deg", "tilt_deg", "max_range_m", "gate_m", "hbw_deg", "vbw_deg"])
        cfg[k] = cs.getValue(k);
      var gates = mgaWxRadar.scanAzimuth(cells, cfg);
      forindex (var g; gates) {
        if (gates[g] == nil) continue;
        print(sprintf("XCHK %d %d %.9f %.9f %s", cs.getIndex(), g, gates[g].dbz, gates[g].atten, gates[g].id));
        count += 1;
      }
    }
    print("XCHK-END " ~ count);
    # optional: open the radar screen too, for a picture
    if (getprop("/test/open-radar")) { mgaWxRadar.open(); print("XCHK radar open"); }
  };
  var t = maketimer(3, func { t.stop(); run(); });
  setlistener("/sim/signals/fdm-initialized", func(v) { if (v.getBoolValue()) t.start(); }, 1, 0);
};
