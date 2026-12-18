# mga-wildlife activity: when and where each animal is about (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
# Pure Nasal (no property tree) so nasal-run can test it. Every factor is 0..1 and they multiply.
# Twilight is a solar-elevation distribution per animal, never a global on/off switch
# (aircraft/fleet-round/docs/WILDLIFE-FLEET-ARCHITECTURE.md section 4).
#
# EVIDENCE: the shapes below are ENGINEERING ESTIMATES chosen to follow the documented field
# patterns qualitatively; none is a measured activity curve for KEZM, KCON or any one site:
#  - House sparrows are diurnal; they leave the roost around civil dawn and go back around sunset,
#    shelter in strong wind and rain, and keep low (most flights a few metres up between cover).
#  - Swarming midges (Chironomidae and similar) swarm at dusk and dawn over markers near water and
#    grass, only in light wind and only when it is warm enough; few or none in a Georgia winter.
#  - Dragonflies are mainly diurnal, need warm air to fly, and some hunt into early twilight where
#    insects are swarming.
#  - Tiny insects drifting in the air ("aerial plankton") are why a windshield collects bugs on a
#    warm evening even when no swarm is visible; their density falls off with height.

var clamp01 = func(x) { x < 0 ? 0 : (x > 1 ? 1 : x) };
# 0 at a, 1 at b (works either way round), smooth in between.
var ramp = func(x, a, b) {
    var t = clamp01((x - a) / (b - a));
    return t * t * (3 - 2 * t);
};
var bell = func(x, centre, half_width) {
    var d = (x - centre) / half_width;
    return math.exp(-d * d);
};

# Month 1..12, northern-hemisphere south-east US. Adult insect abundance by season (estimate).
var MIDGE_MONTH = [0.2, 0.3, 0.6, 0.9, 1, 1, 1, 1, 1, 0.9, 0.5, 0.25];
var DRAGONFLY_MONTH = [0.0, 0.05, 0.4, 0.8, 1, 1, 1, 1, 1, 0.8, 0.4, 0.05];
var month_factor = func(table, month) {
    var m = int(month);
    if (m < 1 or m > 12) return 1;
    return table[m - 1];
};

var sparrow = func(sun_el_deg, wind_mps, rain_norm, temp_c) {
    var sun = ramp(sun_el_deg, -4, 3);
    if (sun_el_deg > 50) sun *= 1 - 0.25 * ramp(sun_el_deg, 50, 65);   # quieter at high noon
    var wind = 1 - 0.7 * ramp(wind_mps, 8, 15);
    var rain = 1 - 0.8 * clamp01(rain_norm);
    var cold = 1 - 0.4 * ramp(-temp_c, 5, 15);                          # fewer flights in hard frost
    return clamp01(sun * wind * rain * cold);
};

var midge_swarm = func(sun_el_deg, wind_mps, rain_norm, temp_c, month) {
    var temp = ramp(temp_c, 6, 16);
    var wind = 1 - ramp(wind_mps, 1.5, 4.0);                            # swarms break up in wind
    var night = ramp(sun_el_deg, -14, -8);
    var sun = night * (0.3 + 0.7 * bell(sun_el_deg, 1, 7));             # dusk and dawn peak
    var rain = 1 - clamp01(rain_norm);
    return clamp01(temp * wind * sun * rain * month_factor(MIDGE_MONTH, month));
};

var dragonfly = func(sun_el_deg, wind_mps, rain_norm, temp_c, month) {
    var temp = ramp(temp_c, 15, 22);
    var sun = ramp(sun_el_deg, -3, 5);
    var wind = 1 - ramp(wind_mps, 6, 12);
    var rain = 1 - clamp01(rain_norm);
    return clamp01(temp * sun * wind * rain * month_factor(DRAGONFLY_MONTH, month));
};

# Small insects carried in the air: drives windshield splats with no visible swarm.
# Not suppressed by wind (wind carries them); falls off with height above ground.
var aerial_insects = func(sun_el_deg, rain_norm, temp_c, month, agl_m) {
    var temp = ramp(temp_c, 8, 20);
    var night = ramp(sun_el_deg, -16, -8);
    var sun = night * (0.4 + 0.6 * bell(sun_el_deg, 1, 9));
    var rain = 1 - 0.7 * clamp01(rain_norm);
    var height = math.exp(-_max0(agl_m) / 150.0);
    return clamp01(temp * sun * rain * height * month_factor(MIDGE_MONTH, month));
};
var _max0 = func(x) { x < 0 ? 0 : x };

# Habitat class of a scenery material name (geodinfo), for the population densities in wildlife.nas.
var _has = func(name, words) {
    foreach (var w; words) if (find(w, name) >= 0) return 1;
    return 0;
};
var habitat_class = func(material) {
    if (material == nil or material == "") return "unknown";
    var m = string.lc(material);
    # Runway and taxiway paint and pavement (pa_* asphalt, pc_* concrete): nothing lives on it.
    if (substr(m, 0, 3) == "pa_" or substr(m, 0, 3) == "pc_") return "barren";
    # FlightGear's Airport material is the airfield's open infield; airports keep birds off it.
    if (_has(m, ["airport"])) return "open";
    if (_has(m, ["marsh", "bog", "swamp", "wetland", "fen", "saline"])) return "wet";
    if (_has(m, ["ocean", "sea", "lake", "reservoir", "water", "river", "stream", "pond", "lagoon", "estuary"])) return "water";
    if (_has(m, ["town", "urban", "city", "built", "industrial", "commercial", "construction", "port", "transport",
                 "dump", "cemetery", "garden", "greenspace", "tarmac", "asphalt", "concrete", "pavement", "taxiway", "runway", "freeway", "road", "railroad"])) return "built";
    if (_has(m, ["grass", "crop", "pasture", "field", "golf", "park", "orchard", "vineyard", "agric", "herb", "meadow"])) return "open";
    if (_has(m, ["forest", "wood", "rainforest"])) return "forest";
    if (_has(m, ["scrub", "shrub", "heath", "bush"])) return "scrub";
    if (_has(m, ["sand", "rock", "glacier", "ice", "snow", "lava", "dirt", "desert", "barren"])) return "barren";
    return "unknown";
};
