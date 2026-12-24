# Test-only (fgfs-mga, GPL-2.0-or-later): checks that mga-wxradar shows FlightGear's own weather.
# Opens the radar, reads what it found, scans a few radials with the same code the screen uses, switches to a
# practice cell and back, logs "WXCHECK ..." lines and "WXCHECK done pass=N fail=M", then quits FlightGear.
# /test/wx-expect: "rain" (echoes expected) or "dry" (none expected). /test/wx-quit: false to stay open.
var main = func(addon) {
  var pass = 0; var fail = 0;
  var check = func(ok, what) {
    if (ok) pass += 1; else fail += 1;
    print("WXCHECK " ~ (ok ? "PASS " : "FAIL ") ~ what);
  };
  var R = props.globals.getNode("/instrumentation/mga-wxradar", 1);
  var scan = func {
    var cfg = mgaWxRadar.cfgNow();
    var lv = mgaWxRadar.liveRegions(cfg.max_range_m);
    var hits = 0; var best = -99;
    foreach (var az; [-60, -30, 0, 30, 60]) {
      cfg.az_offset_deg = az;
      foreach (var g; mgaWxRadar.scanLive(lv.regions, cfg)) {
        if (g == nil) continue;
        hits += 1; if (g.dbz > best) best = g.dbz;
      }
    }
    return {lv: lv, hits: hits, best: best};
  };
  var step = 0; var waits = 0;
  var t = maketimer(4, func {
    step += 1;
    if (step == 1) {
      # bench screenshots only: close the start-up dialogs named in /test/close-dialogs (space-separated)
      foreach (var d; split(" ", getprop("/test/close-dialogs") or ""))
        if (size(d)) fgcommand("dialog-close", props.Node.new({"dialog-name": d}));
      mgaWxRadar.open(); R.setValue("mode", "WX"); R.setValue("range-nm", 20);
      print(sprintf("WXCHECK weather rain-norm %.2f snow-norm %.2f metar %s aw %s",
        getprop("/environment/rain-norm") or 0, getprop("/environment/snow-norm") or 0,
        getprop("/environment/metar/data") or "-", mgaWxRadar.awRunning() ? "on" : "off"));
      return;
    }
    if (step == 3) {
      var s = scan();
      # Advanced Weather builds its tiles over the first minute or so: give it up to 2 minutes
      if (mgaWxRadar.awRunning() and size(s.lv.regions) == 0 and waits < 30) {
        waits += 1; step = 2;
        var lw = globals["local_weather"]; var nr = 0;
        foreach (var ev; lw.effectVolumeArray) if (contains(ev, "rain_flag") and ev.rain_flag) nr += 1;
        print(sprintf("WXCHECK waiting for Advanced Weather: %d effect volumes, %d with rain", size(lw.effectVolumeArray), nr));
        return;
      }
      print(sprintf("WXCHECK live source=%s regions=%d status=%s gates=%d best=%.1f dBZ sweeps=%d weather=%s",
        s.lv.source, size(s.lv.regions), s.lv.note, s.hits, s.best, R.getValue("sweeps") or 0, mgaWxRadar.weatherSource()));
      foreach (var rg; s.lv.regions)
        print(sprintf("WXCHECK region %s %s %.1f dBZ base %d top %d m, fade %d m, size %d m", rg.id, rg.kind, rg.dbz, rg.base, rg.top, rg.w, rg.inr));
      check(R.getValue("source") == "live", "the radar starts on FlightGear's weather");
      var want = getprop("/test/wx-expect") or "rain";
      if (want == "rain") {
        check(size(s.lv.regions) > 0, "rain regions found");
        check(s.hits > 0, "echoes on the scan");
      } else {
        check(s.hits == 0, "no echoes from a dry sky");
      }
      mgaWxRadar.practiceCell();
      return;
    }
    if (step == 4) {
      check(R.getValue("source") == "synthetic", "a practice cell switches to the instructor's cells");
      mgaWxRadar.useLive();
      check(R.getValue("source") == "live", "back to FlightGear's weather");
      print(sprintf("WXCHECK done pass=%d fail=%d", pass, fail));
      t.stop();
      if (getprop("/test/wx-quit") != 0) { var q = maketimer(2, func fgcommand("exit")); q.singleShot = 1; q.start(); }
    }
  });
  setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) t.start(); }, 1, 0);
};
