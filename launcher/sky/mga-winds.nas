# mga-winds.nas: NOAA winds aloft in place of FlightGear's guess (fgfs-mga, sky round 2)
#
# With live weather on, FlightGear makes the winds above the ground layer by turning and scaling the
# METAR's surface wind (Environment/metarinterpolator.xml: wind-heading-change-deg and
# wind-speed-change-rel on /environment/config/aloft/entry[0..4]). This module sets those five aloft
# entries from the National Weather Service winds aloft forecast instead (the FB bulletins: 3,000 to
# 39,000 ft at about 170 US stations, fetched by winds-aloft.py), for where the aircraft is:
#   - the forecast whose "for use" window holds the sim time (6, 12 or 24 h); none: FlightGear's guess
#   - the nearest stations within 250 nm (up to 3), blended by inverse distance squared on the wind
#     vector; none in range (outside the US, or at sea): FlightGear's guess
#   - FlightGear has only five aloft entries, so they hold the five forecast levels around the aircraft's
#     altitude (two below, three above) and move as it climbs or descends; between two forecast levels
#     FlightGear interpolates linearly, as the forecast is meant to be read.
# Only the wind changes; temperatures and everything else stay as FlightGear's weather makes them.
# Nothing happens when live weather is off, or when the launcher's own "Winds aloft" choice already set
# the aloft winds (metar-updates-winds-aloft false at start).
#
# Properties under /environment/mga-winds: file (from fgfs-mga), enabled (default true; false gives
# FlightGear's guess back), status, stations (the ones in use), level[0..4]/{ft,dir,kt}.

var NM = 1852.0;
var RANGE_NM = 250;
var NEAREST = 3;
var WINDOW = 5;
var D2R = math.pi / 180;

# --- pure parts (tested with launcher/sky/tests/test_winds_nasal.sh) ------------------------------

var days_from_civil = func(y, m, d) {        # Howard Hinnant's algorithm: days since 1970-01-01
  y -= (m <= 2);
  var era = math.floor(y / 400);
  var yoe = y - era * 400;
  var mp = m > 2 ? m - 3 : m + 9;
  var doy = math.floor((153 * mp + 2) / 5) + d - 1;
  var doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy;
  return era * 146097 + doe - 719468;
}
var epoch = func(y, mo, d, h, mi, s) { return days_from_civil(y, mo, d) * 86400 + h * 3600 + mi * 60 + s; }

var parse = func(text) {                     # -> [bulletin, ...]; bulletin {valid, from, to, stations{id: {ft: [dir, kt]}}}
  var bs = {};
  var out = [];
  foreach (var line; split("\n", text)) {
    var f = split("|", line);
    if (f[0] == "B" and size(f) == 5) {
      var b = { valid: num(f[2]), from: num(f[3]), to: num(f[4]), stations: {} };
      if (b.valid == nil or b.from == nil or b.to == nil) continue;
      bs[f[1]] = b;
      append(out, b);
    } elsif (f[0] == "S" and size(f) == 4 and contains(bs, f[1])) {
      var lv = {};
      foreach (var e; split(";", f[3])) {
        var p = split("/", e);
        if (size(p) < 3) continue;
        var ft = num(p[0]); var dir = num(p[1]); var kt = num(p[2]);
        if (ft == nil or dir == nil or kt == nil) continue;
        lv[ft] = [dir, kt];
      }
      if (size(lv)) bs[f[1]].stations[f[2]] = lv;
    }
  }
  return out;
}

var pick = func(bulletins, t) {              # the bulletin for use at t; the latest-issued if windows overlap
  var best = nil;
  foreach (var b; bulletins)
    if (b.from <= t and t < b.to and size(b.stations) and (best == nil or b.valid < best.valid)) best = b;
  return best;                               # (shortest lead time: the 6 h forecast beats the 12 h one)
}

var gc_nm = func(lat1, lon1, lat2, lon2) {   # great-circle distance, nm (haversine, mean Earth radius)
  var a = math.sin((lat2 - lat1) * D2R / 2);
  var b = math.sin((lon2 - lon1) * D2R / 2);
  var h = a * a + math.cos(lat1 * D2R) * math.cos(lat2 * D2R) * b * b;
  return 2 * 6371000 * math.asin(math.min(1, math.sqrt(h))) / NM;
}

# near: [[station_levels, distance_nm], ...] nearest first. -> [dir, kt] at ft, or nil
var blend = func(near, ft) {
  var u = 0; var v = 0; var w = 0; var n = 0;
  foreach (var s; near) {
    if (n >= NEAREST) break;
    if (!contains(s[0], ft)) continue;
    var d = s[0][ft];
    if (s[1] < 5) { if (n == 0) return [d[0], d[1]]; break; }   # practically at the station
    var wt = 1 / (s[1] * s[1]);
    u += wt * d[1] * math.sin(d[0] * D2R);   # vector of where the wind comes from; same weights either way
    v += wt * d[1] * math.cos(d[0] * D2R);
    w += wt; n += 1;
  }
  if (w == 0) return nil;
  u /= w; v /= w;
  var kt = math.sqrt(u * u + v * v);
  var dir = kt < 0.5 ? 0 : math.mod(math.atan2(u, v) / D2R + 360, 360);
  return [dir, kt];
}

var window = func(levels, alt_ft) {          # levels sorted ascending -> the WINDOW of them around alt_ft
  var n = size(levels);
  if (n <= WINDOW) return levels;
  var k = 0;
  while (k < n and levels[k] <= alt_ft) k += 1;
  var s = math.max(0, math.min(n - WINDOW, k - 2));
  return subvec(levels, s, WINDOW);
}

# --- FlightGear part --------------------------------------------------------------------------------

var root = nil;
var bulletins = [];
var where = {};                              # station id -> [lat, lon], or 0 when not found
var todo = [];
var applied = 0;
var saved = nil;
var status = "";
var timer = nil;
var resolve_timer = nil;
var aloft = func(i) { props.globals.getNode("/environment/config/aloft/entry[" ~ i ~ "]", 1); }

var report = func(s) { if (s != status) { print("mga-winds: ", s); status = s; root.setValue("status", s); } }

var sim_epoch = func {
  var t = props.globals.getNode("/sim/time/utc");
  return epoch(t.getValue("year"), t.getValue("month"), t.getValue("day"),
               t.getValue("hour"), t.getValue("minute"), t.getValue("second"));
}

var locate = func(id) {                      # FB stations are mostly VORs, some airports
  var navs = findNavaidsByID(id, "vor");
  if (size(navs)) return [navs[0].lat, navs[0].lon];          # nearest of that name to the aircraft
  foreach (var icao; ["K" ~ id, "P" ~ id, id]) {
    var a = airportinfo(icao);
    if (a != nil) return [a.lat, a.lon];
  }
  return 0;
}

var resolve = func {                         # a few station positions per frame, not all at once
  for (var i = 0; i < 12 and size(todo); i += 1) {
    var id = pop(todo);
    where[id] = call(locate, [id], nil, nil, var err = []);
    if (size(err)) where[id] = 0;
  }
  if (!size(todo)) { resolve_timer.stop(); update(); }
}

var restore = func {
  if (!applied) return;
  for (var i = 0; i < WINDOW; i += 1) {
    var e = aloft(i);
    e.setValue("elevation-ft", saved[i][0]);
    e.setValue("wind-from-heading-deg", saved[i][1]);
    e.setValue("wind-speed-kt", saved[i][2]);
  }
  setprop("/environment/params/metar-updates-winds-aloft", 1);   # FlightGear's guess takes over again
  root.setValue("stations", "");
  applied = 0;
}

var update = func {
  if (!root.getNode("enabled", 1).getBoolValue()) { restore(); report("off (enabled is false): FlightGear's own upper winds"); return; }
  if (!getprop("/environment/realwx/enabled")) { restore(); report("live weather is off: nothing changed"); return; }
  if (size(todo)) return;                    # still finding stations
  var b = pick(bulletins, sim_epoch());
  if (b == nil) { restore(); report("no NOAA forecast for the sim time: FlightGear's own upper winds"); return; }
  var lat = getprop("/position/latitude-deg"); var lon = getprop("/position/longitude-deg");
  var near = [];
  var names = [];
  foreach (var id; keys(b.stations)) {
    var p = where[id];
    if (p == nil or p == 0) continue;
    var d = gc_nm(lat, lon, p[0], p[1]);
    if (d <= RANGE_NM) append(near, [b.stations[id], d, id]);
  }
  near = sort(near, func(a, c) { a[1] - c[1] });
  if (!size(near)) { restore(); report("no NOAA station within 250 nm: FlightGear's own upper winds"); return; }
  var have = {};
  foreach (var s; near) foreach (var ft; keys(s[0])) have[ft] = 1;
  var levels = sort(keys(have), func(a, c) { a - c });
  var win = window(levels, getprop("/position/altitude-ft") or 0);
  if (size(win) < 2) { restore(); report("too few forecast levels near here: FlightGear's own upper winds"); return; }
  while (size(win) < WINDOW) append(win, win[-1] + 1000 * (WINDOW - size(win)));   # pad; same wind as the top
  if (!applied) {
    saved = [];
    for (var i = 0; i < WINDOW; i += 1) {
      var e = aloft(i);
      append(saved, [e.getValue("elevation-ft"), e.getValue("wind-from-heading-deg"), e.getValue("wind-speed-kt")]);
    }
    setprop("/environment/params/metar-updates-winds-aloft", 0);
    applied = 1;
  }
  var top = nil;
  for (var i = 0; i < WINDOW; i += 1) {
    var w = blend(near, win[i]);
    if (w == nil) w = top;                   # padding levels above the forecast's top
    if (w == nil) w = [0, 0];
    top = w;
    var e = aloft(i);
    e.setDoubleValue("elevation-ft", win[i]);
    e.setDoubleValue("wind-from-heading-deg", w[0]);
    e.setDoubleValue("wind-speed-kt", w[1]);
    root.getNode("level[" ~ i ~ "]", 1).setValues({ ft: win[i], dir: math.round(w[0]), kt: math.round(w[1]) });
  }
  for (var i = 0; i < size(near) and i < NEAREST; i += 1)
    append(names, sprintf("%s %.0f nm", near[i][2], near[i][1]));
  root.setValue("stations", string.join(", ", names));
  report(sprintf("on: NOAA forecast valid %02d%02dZ, %s", math.mod(math.floor(b.valid / 3600), 24),
                 math.mod(math.floor(b.valid / 60), 60), string.join(", ", names)));
}

var start = func {
  root = props.globals.getNode("/environment/mga-winds", 1);
  if (root.getNode("enabled") == nil) root.getNode("enabled", 1).setBoolValue(1);
  var file = root.getValue("file");
  if (file == nil) { report("no winds aloft file given; off"); return; }
  if (!getprop("/environment/params/metar-updates-winds-aloft")) {
    report("the launcher's winds aloft choice is in use: nothing changed"); return;
  }
  var text = call(io.readfile, [file], nil, nil, var err = []);
  if (size(err)) { report("cannot read " ~ file ~ ": off"); return; }
  bulletins = parse(text);
  if (!size(bulletins)) { report("no forecast in " ~ file ~ ": off"); return; }
  var ids = {};
  foreach (var b; bulletins) foreach (var id; keys(b.stations)) ids[id] = 1;
  todo = keys(ids);
  timer = maketimer(10, update);             # kept in the namespace: an unreferenced timer is garbage-collected
  resolve_timer = maketimer(0, resolve);
  timer.start();
  resolve_timer.start();
  setlistener(root.getNode("enabled"), func update(), 0, 0);
  setlistener("/sim/signals/exit", func restore(), 0, 0);
  report(sprintf("finding %d stations", size(todo)));
}

if (contains(globals, "setlistener") and contains(globals, "findNavaidsByID"))
  setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue() and root == nil) start(); }, 1, 0);
