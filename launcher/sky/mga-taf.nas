# mga-taf.nas: a TAF's turbulence layers in the sim, near the aerodrome (fgfs-mga, Weather Studio)
#
# The Weather Studio can fly the turbulence a TAF forecasts. Military TAFs carry it as 5-groups
# (5BhBhBhBtL, AFMAN 15-124 chapter 1): a kind and intensity, a base in hundreds of feet above the field and
# a thickness in thousands of feet. At launch, panel-studio/tools/studio_args.py reads the station's TAF,
# takes the layers in force (prevailing conditions; TEMPO groups are intermittent and left out) and passes
# them here as /environment/mga-taf/layer[n]/{base-agl-ft,top-agl-ft,magnitude-norm}, with the station's
# position and field elevation.
#
# This module sets turbulence/magnitude-norm on FlightGear's own weather entries, the two boundary-layer
# entries (heights above ground) and the five aloft entries (heights above sea level, moved by mga-winds.nas
# as you climb), to the strongest layer that holds each entry's height above the field. FlightGear then
# interpolates between the entries by altitude as it always does. The intensity is FlightGear's own scale,
# from its weather dialog: light 1/3, moderate 2/3, severe 1 (extreme is 1 too; FlightGear has no step above).
# A TAF covers the aerodrome: full strength within 5 statute miles of the station, fading to nothing at
# 10 statute miles (the vicinity). An entry never gets less turbulence than FlightGear's weather gave it.
#
# Properties under /environment/mga-taf: enabled (default true), status, weight, distance-nm.

var NM_PER_SM = 0.868976;
var FULL_NM = 5 * NM_PER_SM;
var ZERO_NM = 10 * NM_PER_SM;
var D2R = math.pi / 180;

# --- pure parts (tested with launcher/sky/tests/test_taf_nasal.sh) --------------------------------------

var gc_nm = func(lat1, lon1, lat2, lon2) {
  var p1 = lat1 * D2R; var p2 = lat2 * D2R;
  var dp = p2 - p1; var dl = (lon2 - lon1) * D2R;
  var a = math.sin(dp / 2) * math.sin(dp / 2) + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
  return 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a)) * 3440.065;
}

var weight = func(d_nm) {                    # 1 over the aerodrome, 0 beyond its vicinity
  if (d_nm <= FULL_NM) return 1;
  if (d_nm >= ZERO_NM) return 0;
  return (ZERO_NM - d_nm) / (ZERO_NM - FULL_NM);
}

var layer_magnitude = func(layers, h_agl) {  # layers: [[base, top, magnitude], ...]; strongest holding h_agl
  var m = 0;
  foreach (var L; layers)
    if (h_agl >= L[0] and h_agl <= L[1] and L[2] > m) m = L[2];
  return m;
}

# --- FlightGear part --------------------------------------------------------------------------------

var root = nil;
var layers = [];
var station = nil;                           # [lat, lon, elev_ft]
var entries = [];                            # [node, kind, original magnitude]
var status = "";
var timer = nil;

var report = func(s) { if (s != status) { print("mga-taf: ", s); status = s; root.setValue("status", s); } }

var restore = func {
  foreach (var e; entries) e[0].setDoubleValue("turbulence/magnitude-norm", e[2]);
}

var update = func {
  if (!root.getNode("enabled", 1).getBoolValue()) { restore(); report("off (enabled is false)"); return; }
  var d = gc_nm(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), station[0], station[1]);
  var w = weight(d);
  root.setDoubleValue("distance-nm", d);
  root.setDoubleValue("weight", w);
  foreach (var e; entries) {
    var h = e[0].getValue("elevation-ft") or 0;
    if (e[1] == "aloft") h -= station[2];    # aloft entries are above sea level, the TAF's layers above the field
    var m = layer_magnitude(layers, h) * w;
    e[0].setDoubleValue("turbulence/magnitude-norm", math.max(e[2], m));
  }
  report(w > 0 ? sprintf("on: %s's TAF turbulence, %.1f nm from the station (strength %.0f%%)", root.getValue("station"), d, w * 100)
               : sprintf("%.1f nm from %s: beyond the TAF's vicinity, FlightGear's own turbulence", d, root.getValue("station")));
}

var start = func {
  root = props.globals.getNode("/environment/mga-taf", 1);
  if (root.getNode("enabled") == nil) root.getNode("enabled", 1).setBoolValue(1);
  var n = root.getValue("layer-count") or 0;
  for (var i = 0; i < n; i += 1) {
    var L = root.getNode("layer[" ~ i ~ "]");
    if (L == nil) continue;
    append(layers, [L.getValue("base-agl-ft") or 0, L.getValue("top-agl-ft") or 0, L.getValue("magnitude-norm") or 0]);
  }
  if (!size(layers) or root.getValue("lat") == nil or root.getValue("lon") == nil) { report("no TAF turbulence given; off"); return; }
  var elev = root.getValue("elev-ft");
  if (elev == nil) {                         # no field elevation: the aloft entries can't be placed, boundary only
    report("no field elevation: boundary layer only");
  }
  station = [root.getValue("lat"), root.getValue("lon"), elev or 0];
  foreach (var kind; ["boundary", "aloft"]) {
    if (kind == "aloft" and elev == nil) continue;
    foreach (var e; props.globals.getNode("/environment/config/" ~ kind, 1).getChildren("entry"))
      append(entries, [e, kind, e.getValue("turbulence/magnitude-norm") or 0]);
  }
  timer = maketimer(1, update);             # kept in the namespace: an unreferenced timer is garbage-collected
  timer.start();
  setlistener(root.getNode("enabled"), func update(), 0, 0);
  setlistener("/sim/signals/exit", func restore(), 0, 0);
  update();
}

if (contains(globals, "setlistener") and contains(globals, "maketimer"))
  setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue() and root == nil) start(); }, 1, 0);
