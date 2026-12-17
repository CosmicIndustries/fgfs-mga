# mga-globe.nas (fgfs-mga sky): the Earth below you above 190,000 ft.
#
# FlightGear draws scenery tiles only a few tens of km around the aircraft, and above about 200,000 ft its
# renderer clears to black, so the ground under a very high flight was a black hole. Up there the whole
# Earth disc is in view (horizon 900+ km away at 200,000 ft). This draws it with FlightGear's own Earthview
# globe (fgdata Models/Astro, NASA Visible Earth textures for August, GPL fgdata) the way Earthview does:
# a sphere 58.03 km in radius placed under the eye at a matching scaled height, so every angle (horizon
# dip, the size of the disc, where each coast lies) is that of the real Earth seen from your altitude.
# Unlike Earthview's own start(), it changes no weather, visibility or scattering setting, and it uses the
# mean Earth radius (6,371 km; Earthview uses 5,800 km, which makes the horizon dip too deep).
# The static cloud map is left out: its shadows are switched off while the globe shows, and put back.
# GPL-2.0-or-later.
#
#   /environment/mga-globe/enter-ft   show from this altitude (default 190000)
#   /environment/mga-globe/exit-ft    hide below this one (default 180000)
#   /environment/mga-globe/visibility-m  haze on the globe (default 80000, the value Earthview's planet
#                                      shader is tuned for; the weather's ground visibility would grey it out)
#   /environment/mga-globe/active     (output)

var R_EARTH = 6371000.0;   # m, mean radius: the scale's reference
var R_MODEL = 58030.0;     # m, radius of the Earthview tiles (Models/Astro/earth_*.xml scale animation)
var TILES = ["N1", "N2", "N3", "N4", "S1", "S2", "S3", "S4"];
var nodes = [];
var shadow_was = nil;
var root = nil;
var loop = nil;
var exit_listener = nil;

var place = func {
  var alt_ft = getprop("/position/altitude-ft");
  var alt_m = alt_ft * FT2M;
  # the eye stays alt_m * scale above the model surface, whose centre is straight below
  var scaled = R_MODEL / R_EARTH * alt_m;
  setprop("/earthview/elevation-ft", (alt_m - scaled - R_MODEL) * M2FT);
  var lat = getprop("/position/latitude-deg");
  var lon = getprop("/position/longitude-deg");
  setprop("/earthview/latitude-deg", lat);
  setprop("/earthview/longitude-deg", lon);
  setprop("/earthview/heading-deg", 90);   # Earthview's orientation (earthview.nas control_loop)
  setprop("/earthview/pitch-deg", 0);
  setprop("/earthview/roll-deg", -(90 - lat));
  setprop("/earthview/yaw-deg", -lon);
}

var show = func {
  shadow_was = getprop("/earthview/cloud-shadow-flag");
  setprop("/earthview/cloud-shadow-flag", 0);
  place();
  var models = props.globals.getNode("/models", 1);
  var ev = props.globals.getNode("/earthview", 1);
  foreach (var t; TILES) {
    var m = nil;
    for (var k = 0; 1; k += 1) if (models.getChild("model", k, 0) == nil) { m = models.getChild("model", k, 1); break; }
    m.setValues({ "path": "Models/mga-globe/earth_" ~ t ~ ".xml",
                  "latitude-deg-prop": "/earthview/latitude-deg", "longitude-deg-prop": "/earthview/longitude-deg",
                  "elevation-ft-prop": "/earthview/elevation-ft", "heading-deg-prop": "/earthview/heading-deg",
                  "pitch-deg-prop": "/earthview/pitch-deg", "roll-deg-prop": "/earthview/roll-deg" });
    m.getNode("load", 1).remove();
    append(nodes, m);
  }
  root.getNode("active", 1).setBoolValue(1);
  print("mga-globe: on at ", int(getprop("/position/altitude-ft")), " ft");
}

var hide = func {
  foreach (var m; nodes) m.remove();
  nodes = [];
  if (shadow_was != nil) setprop("/earthview/cloud-shadow-flag", shadow_was);
  root.getNode("active", 1).setBoolValue(0);
  print("mga-globe: off at ", int(getprop("/position/altitude-ft")), " ft");
}

var update = func {
  var alt = getprop("/position/altitude-ft") or 0;
  var on = size(nodes) > 0;
  if (!on and alt >= (root.getValue("enter-ft") or 190000)) show();
  elsif (on and alt < (root.getValue("exit-ft") or 180000)) hide();
  elsif (on) place();
}

var start = func {
  root = props.globals.getNode("/environment/mga-globe", 1);
  root.getNode("active", 1).setBoolValue(0);
  loop = maketimer(0, update);       # every frame while shown (the globe follows the eye)
  loop.start();
  if (root.getValue("visibility-m") == nil) root.getNode("visibility-m", 1).setDoubleValue(80000);
  exit_listener = setlistener("/sim/signals/exit", func { loop.stop(); if (size(nodes)) hide(); });
}

if (contains(globals, "setlistener"))
  setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue() and root == nil) start(); }, 1, 0);
