# mga-wildlife manager: birds and bug swarms around your aircraft (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
# Loaded into namespace mgaWildlife after kernel.nas and activity.nas.
#
# What it does each frame:
#  - keeps a small population of house sparrows, midge swarms and hawker dragonflies near the
#    aircraft, spawned where the scenery and the time, weather and season suit each animal
#    (activity.nas), up to the density sliders;
#  - moves them with the ambient flock kernel (kernel.nas = aircraft/wildlife/ambient.py): bounded
#    acceleration, airspeed and turn rate, air-relative flight in the real wind, position integrated
#    from velocity (no teleporting, no paths);
#  - flaps their wings (sparrows flap-bound; dragonflies 36 Hz four-wing), banks them into turns;
#  - finds aircraft contacts with a swept-sphere test (impact.py) and publishes each one under
#    /sim/mga-wildlife/strike and /sim/mga-wildlife/insects for the strike package to use;
#  - puts insect splats on the windshield (splats.nas).
# It changes nothing of the aircraft, its FDM, or FlightGear's world. Strike damage is not here.
#
# Rendering: FlightGear's /models/model[] placement manager, one pre-made slot model per animal
# (Models/slots), loaded once and hidden when unused.

var ROOT = "/sim/mga-wildlife";
var FT = 0.3048;
var R_EARTH = 6378137.0;

# ---- Species values for the ambient layer -------------------------------------------------------
# ENGINEERING ESTIMATES for ambient visuals and contacts, NOT species-profile data: the profile
# registry (aircraft/wildlife/species-profiles.json) deliberately has no flight envelope for either
# species, and these do not fill it. Masses are the profile's measured means where it has one.
var SPECIES = {
    "sparrow": {
        limits: kernel.Limits(13.0, 8.0, 200.0, 25.0),
        config: kernel.FlockConfig(12.0, 1.2, 1.6, 0.8, 0.45),
        mass_kg: 0.0246,          # measured takeoff-trial mean (species-profiles.json)
        cruise_mps: 9.0,          # estimate
        agl: [2.0, 25.0],         # keeps low between cover (estimate)
        alert_m: 40.0,            # starts escaping an approaching aircraft inside this (estimate)
        radius_m: 0.08,
        flap_hz: 22.4,            # measured at takeoff; reused for flapping bursts (estimate)
        flap_s: 0.30, bound_s: 0.15,   # flap-bounding cycle (estimate)
    },
    "dragonfly": {
        limits: kernel.Limits(9.0, 15.0, 360.0, 30.0),
        config: kernel.FlockConfig(6.0, 1.5, 1.6, 0.0, 0.0),   # no flocking: each hunts alone
        mass_kg: 0.0008,          # estimate
        cruise_mps: 4.0,
        agl: [1.0, 12.0],
        alert_m: 4.0,
        radius_m: 0.04,
        flap_hz: 36.0,            # Norberg hovering input (species-profiles.json)
    },
    "swarm": {
        # One agent per swarm centre: midges hold station over a marker and drift in wind.
        limits: kernel.Limits(1.5, 1.0, 90.0, 0.0),
        config: kernel.FlockConfig(1.0, 0.5, 0.0, 0.0, 0.0),
        mass_kg: 0.001,
        cruise_mps: 0.0,
        agl: [1.0, 8.0],
        alert_m: 0,
        radius_m: 1.5,
    },
};
var BUDGET = kernel.Budget();
var SLOT_COUNT = {"sparrow": 48, "dragonfly": 8, "swarm": 10, "deer": 16, "coyote": 4, "frog": 10, "tvulture": 20, "bvulture": 12, "hog": 16, "turkey": 20, "rabbit": 24, "egg": 6, "dolphin": 30, "whale": 8, "santa": 1};   # = tools/build_models.py SLOTS
var SPAWN_ABOVE_AGL_M = 800;    # above this you can't see a 0.16 m bird; nothing is kept

# ---- Real populations --------------------------------------------------------------------------------
# Animals live at fixed places in the world, at the density their habitat holds, whether or not you
# fly past. The world is cut into 250 m cells; each cell has fixed candidate sites (a flock's home, a
# swarm's marker, a dragonfly's beat) drawn from a seed made from the cell's position, so the same
# flock is in the same place every time you come back. A site is occupied when its fixed draw is under
# (habitat density x cell area / group size) x activity now x the slider. Sites near you are flown;
# the rest exist only as their cell's numbers.
#
# Densities, animals per km2 in the air at full activity:
#  - Small birds ("sparrow" in the code and properties; one bird model, coloured as Georgia's commonest
#    songbirds in Georgia, see BIRDS), DERIVED:
#    Rosenberg et al. 2019 (Science 366:120-124) estimate about 7.2 billion breeding birds in the
#    United States and Canada, on about 18 million km2 of land: about 400 birds per km2 on average.
#    Only some are flying at any moment: ENGINEERING ESTIMATE that a small bird spends about a tenth
#    of daylight in the air, so about 40 per km2 aloft. The split by habitat is an ENGINEERING
#    ESTIMATE that averages back to about 40: towns hold more (sparrows, starlings, pigeons), open
#    water and pavement very few. Forest birds fly above the canopy.
#    (Round 1 used house sparrows alone, 2.5 per km2 from the Virginia Bird Atlas; that left the sky
#    near KEZM empty, because house sparrows are one species of the hundreds you would see.)
#  - Flocks: about 6 birds from April to July (pairs and families), about 7 or 8 from August to
#    March, when many small birds feed in flocks (ENGINEERING ESTIMATE). Bigger winter flocks are
#    real but cost more to fly (each bird steers by its flock-mates), so the size stays modest.
#  - Midge swarms and dragonflies: ENGINEERING ESTIMATES (no area census found for either).
var CELL_M = 250.0;
var DENSITY_KM2 = {
    "sparrow":   { built: 60, open: 40, scrub: 60, wet: 50, forest: 40, water: 5, barren: 2, unknown: 40 },
    "swarm":     { built: 4,  open: 20,  scrub: 10,  wet: 50,  forest: 8,   water: 25, barren: 0, unknown: 10 },
    "dragonfly": { built: 5,  open: 20,  scrub: 10,  wet: 100, forest: 5,   water: 80, barren: 0, unknown: 10 },
};
var CANOPY_M = 18.0;     # height of the pines birds fly over in forest (ENGINEERING ESTIMATE)
var month_now = 6;
var flocking_season = func(month) { month < 4 or month > 7 };
var group_size = func(kind) {
    if (kind != "sparrow") return 1.0;
    return flocking_season(month_now) ? 7.5 : 6.0;
};
var flock_n = func(u) { flocking_season(month_now) ? 3 + int(u * 10) : 2 + int(u * 9) };   # mean 7.5 / 6
var SITES_PER_CELL = { "sparrow": 2, "swarm": 4, "dragonfly": 8 };
# How far out animals are flown (the rest stay as numbers). A small bird is under a pixel past 400 m.
var FAR_M = 200.0;      # flocks beyond this are stepped at half rate (see kernel_step)
var LOAD_M = { "sparrow": 500, "swarm": 300, "dragonfly": 200 };
var UNLOAD_M = { "sparrow": 650, "swarm": 450, "dragonfly": 320 };
var KINDS = ["sparrow", "swarm", "dragonfly"];

# ---- state ----------------------------------------------------------------------------------------
var anchor = nil;        # geo.Coord of the local frame origin
var agents = [];         # kernel agents
var info = {};           # id -> {kind, slot, group, home, ground_m, ...}
var groups = {};         # group id -> {kind, home, heading, ground_m, next_ground}
var slot_used = {"sparrow": {}, "dragonfly": {}, "swarm": {}, "deer": {}, "coyote": {}, "frog": {}, "tvulture": {}, "bvulture": {}, "hog": {}, "turkey": {}, "rabbit": {}, "egg": {}, "dolphin": {}, "whale": {}, "santa": {}};
var slot_loaded = {"sparrow": {}, "dragonfly": {}, "swarm": {}, "deer": {}, "coyote": {}, "frog": {}, "tvulture": {}, "bvulture": {}, "hog": {}, "turkey": {}, "rabbit": {}, "egg": {}, "dolphin": {}, "whale": {}, "santa": {}};
var next_id = 0;
var t_spawn = 0;
var timer = nil;
var basePath = "";
var rng_state = 20261217;
var last_ac = nil;
var ground = nil;
var soaring = nil;          # ground.nas (deer, coyotes, frogs), set by addon-main.nas
var marine = nil;           # marine.nas (dolphins and whales), set by addon-main.nas
var santa = nil;            # santa.nas (the Christmas plane pulled by reindeer), set by addon-main.nas

var rand = func {
    # Deterministic LCG so a scenario seed reproduces (rand() would not).
    rng_state = math.mod(rng_state * 1103515245 + 12345, 2147483648);
    return rng_state / 2147483648.0;
};
var uniform = func(a, b) { a + (b - a) * rand() };

var p = func(path, default) {
    var v = getprop(ROOT ~ "/" ~ path);
    return v == nil ? default : v;
};

# ---- local frame ---------------------------------------------------------------------------------
# The anchor as plain numbers: geo.Coord's lat()/lon() are method calls, and these two run for every
# animal every frame.
var a_lat = 0; var a_lon = 0; var a_ky = D2R * R_EARTH; var a_kx = a_ky;
var set_anchor = func(c) {
    anchor = c;
    a_lat = c.lat(); a_lon = c.lon();
    a_kx = D2R * R_EARTH * math.cos(a_lat * D2R);
};
var to_local = func(lat, lon, alt_m) {
    return [(lon - a_lon) * a_kx, (lat - a_lat) * a_ky, alt_m];
};
var to_geo = func(v) {
    return [a_lat + v[1] / a_ky, a_lon + v[0] / a_kx, v[2]];
};
var aircraft_state = func {
    var lat = getprop("/position/latitude-deg");
    var lon = getprop("/position/longitude-deg");
    var alt = getprop("/position/altitude-ft") * FT;
    if (anchor == nil) set_anchor(geo.Coord.new().set_latlon(lat, lon, alt));
    var pos = to_local(lat, lon, alt);
    var vel = [(getprop("/velocities/speed-east-fps") or 0) * FT,
               (getprop("/velocities/speed-north-fps") or 0) * FT,
               -(getprop("/velocities/speed-down-fps") or 0) * FT];
    var agl = (getprop("/position/altitude-agl-ft") or 0) * FT;
    return { pos: pos, vel: vel, agl: agl, lat: lat, lon: lon,
             hdg: getprop("/orientation/heading-deg") or 0,
             pitch: getprop("/orientation/pitch-deg") or 0,
             roll: getprop("/orientation/roll-deg") or 0 };
};
# Re-centre the frame when the aircraft is 4 km from it, moving every agent with it.
var maybe_reanchor = func(ac) {
    var d = math.sqrt(ac.pos[0] * ac.pos[0] + ac.pos[1] * ac.pos[1]);
    if (d < 4000) return ac;
    var old = anchor;
    var shift = [ac.pos[0], ac.pos[1], 0];
    set_anchor(geo.Coord.new().set_latlon(ac.lat, ac.lon, ac.pos[2]));
    forindex (var i; agents) agents[i].pos = kernel.v_sub(agents[i].pos, shift);
    foreach (var g; keys(groups)) groups[g].home = kernel.v_sub(groups[g].home, shift);
    foreach (var id; keys(info)) {
        var gp = contains(info[id], "gpos") ? info[id].gpos : nil;
        if (gp != nil) info[id].gpos = [gp[0] - shift[0], gp[1] - shift[1]];
    }
    if (ground != nil) ground.shift(shift);
    if (soaring != nil) soaring.shift(shift);
    if (marine != nil) marine.shift(shift);
    if (santa != nil) santa.shift(shift);
    ac.pos = kernel.v_sub(ac.pos, shift);
    return ac;
};
var wind_vector = func {
    # FlightGear gives the direction the wind comes FROM; the air moves the other way.
    return [-(getprop("/environment/wind-from-east-fps") or 0) * FT,
            -(getprop("/environment/wind-from-north-fps") or 0) * FT,
             (getprop("/environment/wind-from-down-fps") or 0) * FT];
};
var ground_and_material = func(v) {
    var g = to_geo(v);
    var info = geodinfo(g[0], g[1]);
    if (info == nil) return nil;
    var mat = "";
    if (info[1] != nil and info[1].names != nil and size(info[1].names)) mat = info[1].names[0];
    return [info[0], mat];
};

# ---- Which small bird a flock is: Georgia's commonest songbirds, coloured on the one bird model ------------
# Shares: Partners in Flight Population Estimates Database v3.1 (2020, BBS 2006-2015), Georgia breeding
# populations. The 15 songbirds with 1 million or more in Georgia are drawn in their own colours; the other 63
# songbirds PIF counts in Georgia (15.7 million together; swallows, martins and crows left out as they don't fly
# like these) are drawn in the plain brown of the model and named "small songbird". A flock is one species.
# Masses: EltonTraits 1.0 (Wilman et al. 2014), from Dunning 2008. Size on screen: the model (a 26.5 g house
# sparrow) scaled by the cube root of the mass ratio, so a 5.8 g gnatcatcher draws at 0.60 and an 88 g blue jay
# at 1.49 (an ESTIMATE of length from mass). Seasons: five are summer visitors that winter on the coast or
# farther south (Cornell's All About Birds); the month shares in SUMMER are ESTIMATES of arrival and leaving.
# PIF counts breeding birds only, so winter visitors (yellow-rumped warblers, juncos, white-throated sparrows)
# are not drawn yet: in winter the same density is shared among the birds that stay. Colours are ESTIMATES
# from field-guide descriptions, as RGB for the back, head, belly (breast), throat and wings (with the tail).
var SUMMER = [0, 0, 0.3, 1, 1, 1, 1, 1, 1, 0.3, 0, 0];
var ALL_YEAR = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1];
var BIRDS = [
    { name: "blue-gray gnatcatcher", latin: "Polioptila caerulea", pif: 14000000, g: 5.8, months: SUMMER,
      m: [[0.55, 0.62, 0.70], [0.55, 0.62, 0.70], [0.88, 0.89, 0.90], [0.88, 0.89, 0.90], [0.15, 0.15, 0.17]] },
    { name: "northern cardinal", latin: "Cardinalis cardinalis", pif: 7800000, g: 42.64, months: ALL_YEAR,
      m: [[0.62, 0.08, 0.06], [0.78, 0.09, 0.07], [0.80, 0.12, 0.09], [0.04, 0.04, 0.04], [0.52, 0.08, 0.06]],
      f: [[0.55, 0.45, 0.35], [0.60, 0.50, 0.38], [0.75, 0.65, 0.50], [0.40, 0.35, 0.30], [0.60, 0.25, 0.15]] },
    { name: "eastern towhee", latin: "Pipilo erythrophthalmus", pif: 4400000, g: 40.03, months: ALL_YEAR,
      m: [[0.05, 0.05, 0.05], [0.05, 0.05, 0.05], [0.70, 0.38, 0.18], [0.05, 0.05, 0.05], [0.06, 0.06, 0.06]],
      f: [[0.40, 0.26, 0.15], [0.40, 0.26, 0.15], [0.70, 0.40, 0.20], [0.40, 0.26, 0.15], [0.35, 0.23, 0.14]] },
    { name: "indigo bunting", latin: "Passerina cyanea", pif: 3200000, g: 14.69, months: SUMMER,
      m: [[0.12, 0.30, 0.75], [0.12, 0.30, 0.75], [0.14, 0.34, 0.78], [0.12, 0.30, 0.75], [0.10, 0.18, 0.45]],
      f: [[0.55, 0.42, 0.30], [0.55, 0.42, 0.30], [0.72, 0.62, 0.50], [0.72, 0.65, 0.55], [0.45, 0.35, 0.25]] },
    { name: "Carolina wren", latin: "Thryothorus ludovicianus", pif: 2000000, g: 18.96, months: ALL_YEAR,
      m: [[0.55, 0.32, 0.17], [0.55, 0.32, 0.17], [0.85, 0.65, 0.42], [0.85, 0.82, 0.75], [0.45, 0.28, 0.15]] },
    { name: "chipping sparrow", latin: "Spizella passerina", pif: 1900000, g: 12.2, months: ALL_YEAR,
      m: [[0.50, 0.38, 0.26], [0.60, 0.30, 0.15], [0.75, 0.76, 0.76], [0.78, 0.78, 0.78], [0.42, 0.30, 0.20]] },
    { name: "blue grosbeak", latin: "Passerina caerulea", pif: 1800000, g: 27.39, months: SUMMER,
      m: [[0.15, 0.22, 0.55], [0.15, 0.22, 0.55], [0.15, 0.22, 0.55], [0.08, 0.08, 0.10], [0.35, 0.22, 0.20]],
      f: [[0.55, 0.40, 0.25], [0.55, 0.40, 0.25], [0.70, 0.58, 0.42], [0.65, 0.55, 0.42], [0.42, 0.30, 0.20]] },
    { name: "northern mockingbird", latin: "Mimus polyglottos", pif: 1700000, g: 48.5, months: ALL_YEAR,
      m: [[0.55, 0.55, 0.53], [0.55, 0.55, 0.53], [0.85, 0.85, 0.83], [0.88, 0.88, 0.86], [0.25, 0.25, 0.25]] },
    { name: "white-eyed vireo", latin: "Vireo griseus", pif: 1600000, g: 11.4, months: SUMMER,
      m: [[0.45, 0.50, 0.30], [0.50, 0.53, 0.40], [0.85, 0.85, 0.70], [0.88, 0.88, 0.86], [0.25, 0.27, 0.22]] },
    { name: "pine warbler", latin: "Setophaga pinus", pif: 1600000, g: 11.79, months: ALL_YEAR,
      m: [[0.50, 0.55, 0.25], [0.65, 0.65, 0.25], [0.85, 0.80, 0.30], [0.88, 0.82, 0.30], [0.40, 0.42, 0.40]] },
    { name: "eastern bluebird", latin: "Sialia sialis", pif: 1400000, g: 27.5, months: ALL_YEAR,
      m: [[0.20, 0.40, 0.80], [0.20, 0.40, 0.80], [0.78, 0.42, 0.20], [0.78, 0.42, 0.20], [0.20, 0.40, 0.82]],
      f: [[0.45, 0.50, 0.60], [0.50, 0.52, 0.58], [0.75, 0.55, 0.40], [0.78, 0.60, 0.45], [0.30, 0.45, 0.70]] },
    { name: "blue jay", latin: "Cyanocitta cristata", pif: 1200000, g: 88.0, months: ALL_YEAR,
      m: [[0.30, 0.45, 0.75], [0.30, 0.45, 0.75], [0.85, 0.86, 0.88], [0.90, 0.90, 0.90], [0.25, 0.40, 0.80]] },
    { name: "brown-headed cowbird", latin: "Molothrus ater", pif: 1100000, g: 40.26, months: ALL_YEAR,
      m: [[0.06, 0.06, 0.07], [0.35, 0.25, 0.18], [0.06, 0.06, 0.07], [0.30, 0.22, 0.16], [0.06, 0.06, 0.07]],
      f: [[0.45, 0.40, 0.35], [0.45, 0.40, 0.35], [0.55, 0.50, 0.45], [0.60, 0.55, 0.50], [0.40, 0.36, 0.32]] },
    { name: "northern parula", latin: "Setophaga americana", pif: 1100000, g: 7.84, months: SUMMER,
      m: [[0.45, 0.55, 0.65], [0.45, 0.55, 0.65], [0.88, 0.88, 0.88], [0.90, 0.80, 0.25], [0.40, 0.48, 0.58]] },
    { name: "eastern phoebe", latin: "Sayornis phoebe", pif: 1000000, g: 19.7, months: ALL_YEAR,
      m: [[0.40, 0.38, 0.33], [0.28, 0.26, 0.24], [0.85, 0.84, 0.78], [0.86, 0.85, 0.80], [0.25, 0.24, 0.22]] },
    { name: "small songbird", latin: "Passeriformes", pif: 15733230, g: 26.51, months: ALL_YEAR, other: 1,
      m: [[0.40, 0.25, 0.15], [0.40, 0.25, 0.15], [0.78, 0.70, 0.56], [0.78, 0.70, 0.56], [0.30, 0.20, 0.13]] },
];
var BIRD_ROLES = ["back", "head", "belly", "bib", "wing"];
var MODEL_G = 26.51;            # the model is a house sparrow (EltonTraits / Dunning 2008)
# The bird of a flock, picked by the share of each one here this month; u in 0..1.
var pick_bird = func(u, month) {
    var tot = 0;
    foreach (var b; BIRDS) tot += b.pif * b.months[month - 1];
    var x = u * tot;
    foreach (var b; BIRDS) {
        x -= b.pif * b.months[month - 1];
        if (x < 0) return b;
    }
    return BIRDS[size(BIRDS) - 1];
};
# Georgia's box (a little of its neighbours falls inside it): the shares above are Georgia's only, so
# elsewhere a flock is drawn as the plain brown small songbird until that place's own counts are loaded.
var GEORGIA = [30.36, 35.00, -85.61, -80.84];
var bird_for = func(lat, lon, u, month) {
    if (lat >= GEORGIA[0] and lat <= GEORGIA[1] and lon >= GEORGIA[2] and lon <= GEORGIA[3]) return pick_bird(u, month);
    return BIRDS[size(BIRDS) - 1];
};
var bird_size = func(b) { math.pow(b.g / MODEL_G, 1 / 3) };
var paint_bird = func(slot, b, female) {
    var cols = (female and contains(b, "f")) ? b.f : b.m;
    var vals = {};
    forindex (var i; BIRD_ROLES)
        foreach (var c; [["r", 0], ["g", 1], ["b", 2]]) vals[BIRD_ROLES[i] ~ "-" ~ c[0]] = cols[i][c[1]];
    props.globals.getNode(slot_root("sparrow", slot), 1).setValues(vals);
};

# ---- slots (one model per animal, loaded once) -----------------------------------------------------
var slot_root = func(kind, i) { ROOT ~ "/slot/" ~ kind ~ "[" ~ i ~ "]" };
var take_slot = func(kind) {
    var max = SLOT_COUNT[kind];
    for (var i = 0; i < max; i += 1) {
        if (contains(slot_used[kind], i)) continue;
        slot_used[kind][i] = 1;
        if (!contains(slot_loaded[kind], i)) {
            var s = slot_root(kind, i);
            setprop(s ~ "/visible", 0);
            var models = props.globals.getNode("/models", 1);
            var j = 0;
            while (models.getChild("model", j, 0) != nil) j += 1;
            var m = models.getChild("model", j, 1);
            m.getNode("path", 1).setValue(basePath ~ "/Models/slots/" ~ kind ~ "-" ~ sprintf("%02d", i) ~ ".xml");
            foreach (var k; ["latitude-deg", "longitude-deg", "elevation-ft", "heading-deg", "pitch-deg", "roll-deg"]) {
                setprop(s ~ "/" ~ k, 0);
                m.getNode(k ~ "-prop", 1).setValue(s ~ "/" ~ k);
            }
            m.getNode("load", 1).remove();
            slot_loaded[kind][i] = 1;
        }
        return i;
    }
    return nil;
};
var free_slot = func(kind, i) {
    if (i == nil) return;
    setprop(slot_root(kind, i) ~ "/visible", 0);
    delete(slot_used[kind], i);
};

# ---- spawning ---------------------------------------------------------------------------------------
var add_agent = func(kind, group, pos, vel) {
    var slot = take_slot(kind);
    if (slot == nil) return nil;
    var sp = SPECIES[kind];
    next_id += 1;
    var id = sprintf("%s-%06d", kind, next_id);
    var bird = kind == "sparrow" ? groups[group].bird : nil;
    var mass = bird != nil ? bird.g / 1000 : sp.mass_kg;
    # Energy for about two hours of flight: an ambient agent is never depleted in a session.
    var a = kernel.Agent(id, kind, pos, vel, mass, (sp.limits.cruise_power_w_per_kg + 1) * mass * 7200);
    append(agents, a);
    info[id] = { kind: kind, slot: slot, group: group, phase: rand(), hdg: 0, bank: 0,
                 insects: 0, radius: sp.radius_m, escaping: 0, k_step: -1, corr: [0, 0, 0], t_k: in_step ? t_step - STEP : t_step, h: STEP, fresh: 1,
                 ground_m: groups[group].ground_m, bird: bird, size: bird != nil ? bird_size(bird) : 1 };
    if (bird != nil) paint_bird(slot, bird, rand() < 0.5);
    return id;
};
var new_group = func(kind, home, ground_m) {
    next_id += 1;
    var gid = kind ~ "-g" ~ next_id;
    groups[gid] = { kind: kind, home: home, heading: uniform(0, 360), ground_m: ground_m,
                    next_ground: 0, demo: 0, canopy: 0, bird: nil };
    return gid;
};
var count = func(kind) {
    var n = 0;
    foreach (var a; agents) if (a.active and info[a.id].kind == kind) n += 1;
    return n;
};
var num_or = func(v, dflt) { v == nil ? dflt : v };
# Where the nearest small bird is from the aircraft, for the Wildlife window ("look there").
var nearest_bird = func(ac) {
    var best = nil;
    var bd = 1e9;
    foreach (var a; agents) {
        if (info[a.id].kind != "sparrow") continue;
        var d = kernel.v_norm(kernel.v_sub(a.pos, ac.pos));
        if (d < bd) { bd = d; best = a; }
    }
    if (best == nil) { setprop(ROOT ~ "/nearest/text", "none flying near you"); return; }
    var rel = kernel.v_sub(best.pos, ac.pos);
    var brg = math.atan2(rel[0], rel[1]) * R2D - ac.hdg;
    brg = math.mod(brg + 540, 360) - 180;
    var side = math.abs(brg) < 15 ? "ahead" : (math.abs(brg) > 165 ? "behind"
        : sprintf("%d deg %s", math.abs(brg), brg > 0 ? "right" : "left"));
    var up = rel[2];
    setprop(ROOT ~ "/nearest/distance-m", bd);
    var bn = info[best.id].bird;
    setprop(ROOT ~ "/nearest/text", sprintf("%s, %d m, %s, %d m %s you", bn == nil ? "small bird" : bn.name, bd, side, math.abs(up), up >= 0 ? "above" : "below"));
};
# The Wildlife window's test flock, measured as drawn: its centre's speed over the ground and climb,
# timed by the real clock (so a sim that runs faster than real time shows up too), once a second.
var tw = nil;
var test_watch = func(gid) {
    tw = { gid: gid, last: nil, rt: 0, st: 0, logs: 0, anchor: anchor };
    setprop(ROOT ~ "/test-flock/text", "measuring...");
};
var test_measure = func(dt) {
    if (tw == nil) return;
    var sum = [0, 0, 0];
    var n = 0;
    foreach (var a; agents) {
        var inf = info[a.id];
        if (inf.group != tw.gid) continue;
        var since = t_now - inf.t_k;
        var fade = since < inf.h ? 1 - since / inf.h : 0;
        sum = kernel.v_add(sum, kernel.v_add(kernel.v_add(a.pos, kernel.v_scale(a.vel, since)), kernel.v_scale(inf.corr, fade)));
        n += 1;
    }
    if (n == 0) { setprop(ROOT ~ "/test-flock/text", "gone (flew out of range)"); tw = nil; return; }
    var c = kernel.v_scale(sum, 1 / n);
    tw.rt += getprop("/sim/time/delta-realtime-sec") or 0;
    tw.st += dt;
    if (tw.last == nil or tw.anchor != anchor) { tw.last = c; tw.rt = 0; tw.st = 0; tw.anchor = anchor; return; }
    if (tw.rt < 1.0) return;
    var d = kernel.v_sub(c, tw.last);
    var gs = math.sqrt(d[0] * d[0] + d[1] * d[1]) / tw.rt;
    var climb = d[2] / tw.rt;
    var ratio = tw.st / tw.rt;
    var away = ac_now == nil ? 0 : kernel.v_norm(kernel.v_sub(c, ac_now.pos));
    var txt = sprintf("%d birds, %.1f m/s, climb %.1f m/s, %d m away", n, gs, climb, away);
    if (math.abs(ratio - 1) > 0.05) txt ~= sprintf(" (sim time runs %.2f x real time)", ratio);
    setprop(ROOT ~ "/test-flock/text", txt);
    setprop(ROOT ~ "/test-flock/speed-mps", gs);
    if (tw.logs < 30) { tw.logs += 1; logprint(LOG_ALERT, "mga-wildlife: test flock " ~ txt); }
    tw.last = c; tw.rt = 0; tw.st = 0;
};
# Where the sim's weather comes from: a live METAR FlightGear fetched and still holds, or not.
# /environment/realwx/metar[0] is only the path of the node FlightGear fills for the nearest station
# (/environment/metar[0] by default); reading it as the node said "no report" even with a live METAR (fixed
# 2026-12-24).
var weather_source = func {
    if (!getprop("/environment/realwx/enabled")) return "set, not live";
    var m = props.globals.getNode(getprop("/environment/realwx/metar[0]") or "/environment/metar[0]");
    if (m == nil) return "live asked for, no report yet";
    var stn = m.getValue("station-id") or "";
    if (m.getValue("failure") or !m.getValue("valid") or (m.getValue("time-to-live") or 0) <= 0)
        return "live asked for, no report" ~ (stn != "" ? " from " ~ stn : "");
    return "live" ~ (stn != "" ? " (" ~ stn ~ ")" : "");
};
var env = func(ac) {
    var sun_el = 90 - (getprop("/sim/time/sun-angle-rad") or 0) * R2D;
    var w = wind_vector();
    return {
        sun_el: sun_el,
        wind: math.sqrt(w[0] * w[0] + w[1] * w[1]),
        rain: getprop("/environment/rain-norm") or 0,
        temp: num_or(getprop("/environment/temperature-degc"), 15),   # 0 C is a real reading, not "missing"
        month: getprop("/sim/time/utc/month") or 6,
    };
};

# Seeded draws for a cell: the same cell always gives the same numbers.
var cell_rng = func(i, j, salt) {
    var st = math.mod(math.abs(i * 73856093 + j * 19349663 + salt * 83492791), 2147483647) + 1;
    return func { st = math.mod(st * 48271, 2147483647); return st / 2147483647.0; };
};
var M_PER_DEG = 111320.0;
var cell_of = func(lat, lon) {
    var lat0 = math.floor(lat);                     # fixed per degree band, so cells never move
    var kx = M_PER_DEG * math.cos(lat0 * D2R);
    return [math.floor(lat * M_PER_DEG / CELL_M), math.floor(lon * kx / CELL_M), lat0];
};
var cells = {};      # "i,j" -> { sites: { kind: [site...] } }
var sites_live = {}; # site id -> group id
var make_cell = func(i, j, lat0) {
    var kx = M_PER_DEG * math.cos(lat0 * D2R);
    var c = { i: i, j: j, sites: {} };
    var salt = 1;
    foreach (var kind; KINDS) {
        var r = cell_rng(i, j, salt);
        salt += 1;
        var list = [];
        for (var k = 0; k < SITES_PER_CELL[kind]; k += 1) {
            var lat = (i + r()) * CELL_M / M_PER_DEG;
            var lon = (j + r()) * CELL_M / kx;
            append(list, { id: kind ~ ":" ~ i ~ ":" ~ j ~ ":" ~ k, kind: kind, lat: lat, lon: lon,
                           u: r(), size_u: r(), h_u: r(), cls: nil, ground: 0 });
        }
        c.sites[kind] = list;
    }
    return c;
};
# Expected chance that a site is occupied at full activity, from its habitat.
var site_p = func(site) {
    var d = DENSITY_KM2[site.kind][site.cls];
    var per_cell = d * CELL_M * CELL_M / 1e6 / group_size(site.kind);
    return per_cell / SITES_PER_CELL[site.kind];
};
var geodinfo_budget = 0;
var unknown_seen = {};
var site_ready = func(site) {
    if (site.cls != nil) return 1;
    if (geodinfo_budget <= 0) return 0;
    geodinfo_budget -= 1;
    var gi = geodinfo(site.lat, site.lon);
    if (gi == nil) return 0;                     # scenery not loaded yet; try again later
    var mat = (gi[1] != nil and gi[1].names != nil and size(gi[1].names)) ? gi[1].names[0] : "";
    site.cls = activity.habitat_class(mat);
    if (site.cls == "unknown" and !contains(unknown_seen, mat)) {
        unknown_seen[mat] = 1;
        logprint(LOG_INFO, "mga-wildlife: scenery material '" ~ mat ~ "' has no habitat class (counts as average)");
    }
    site.ground = gi[0];
    return 1;
};

var start_site = func(site, ac) {
    var pos = to_local(site.lat, site.lon, 0);
    var kind = site.kind;
    var sp = SPECIES[kind];
    if (kind == "sparrow") {
        # Flock size: see flock_n (season); in forest they fly over the treetops.
        var n = flock_n(site.size_u);
        var canopy = site.cls == "forest" ? CANOPY_M : 0;
        var home = [pos[0], pos[1], site.ground + canopy + 3 + site.h_u * 12];
        var gid = new_group("sparrow", home, site.ground);
        groups[gid].canopy = canopy;
        # the same site always holds the same bird in a given month (its own uniforms, mixed)
        groups[gid].bird = bird_for(site.lat, site.lon, math.mod(site.size_u * 9301.0 + site.h_u * 49297.0, 1.0), month_now);
        var hd = groups[gid].heading * D2R;
        var placed = 0;
        for (var k = 0; k < n; k += 1)
            if (add_agent("sparrow", gid, [home[0] + uniform(-6, 6), home[1] + uniform(-6, 6), home[2] + uniform(-2, 2)],
                          [sp.cruise_mps * math.sin(hd), sp.cruise_mps * math.cos(hd), 0]) != nil) placed += 1;
        if (!placed) { delete(groups, gid); return nil; }
        return gid;
    } elsif (kind == "swarm") {
        var id = place_swarm_local([pos[0], pos[1], site.ground + 1.5 + site.h_u * 4.5], site.ground,
                                   1.0 + site.size_u * 1.5, int(100 + site.size_u * 500), 0);
        return id == nil ? nil : info[id].group;
    } else {
        var home = [pos[0], pos[1], site.ground + 2 + site.h_u * 4];
        var gid = new_group("dragonfly", home, site.ground);
        if (add_agent("dragonfly", gid, home, [uniform(-3, 3), uniform(-3, 3), 0]) == nil) { delete(groups, gid); return nil; }
        return gid;
    }
};
var stop_group = func(gid) {
    var ids = [];
    foreach (var a; agents) if (info[a.id].group == gid) append(ids, a.id);
    foreach (var id; ids) remove_agent(id);
    delete(groups, gid);
};
var group_nearest = func(gid, ac) {
    var nearest = 1e9;
    foreach (var a; agents)
        if (info[a.id].group == gid) nearest = kernel._min(nearest, kernel.v_norm(kernel.v_sub(a.pos, ac.pos)));
    return nearest;
};

var populate = func(ac, e) {
    var level = {
        "sparrow": p("bird-density", 1.0) * activity.sparrow(e.sun_el, e.wind, e.rain, e.temp),
        "swarm": p("bug-density", 1.0) * activity.midge_swarm(e.sun_el, e.wind, e.rain, e.temp, e.month),
        "dragonfly": p("bug-density", 1.0) * activity.dragonfly(e.sun_el, e.wind, e.rain, e.temp, e.month),
    };
    setprop(ROOT ~ "/activity/sparrow", level["sparrow"]);
    setprop(ROOT ~ "/activity/midge-swarm", level["swarm"]);
    setprop(ROOT ~ "/activity/dragonfly", level["dragonfly"]);
    month_now = e.month;
    # What the activity was worked out from, for the Wildlife window: the sim's weather at the aircraft.
    setprop(ROOT ~ "/env/temp-c", e.temp);
    setprop(ROOT ~ "/env/wind-mps", e.wind);
    setprop(ROOT ~ "/env/weather", weather_source());
    nearest_bird(ac);
    geodinfo_budget = 6;
    var high = ac.agl > SPAWN_ABOVE_AGL_M;
    var here = cell_of(ac.lat, ac.lon);
    var reach = int(UNLOAD_M["sparrow"] / CELL_M) + 1;
    var wanted = [];
    var near_cells = {};
    for (var di = -reach; di <= reach; di += 1)
        for (var dj = -reach; dj <= reach; dj += 1) {
            var key = (here[0] + di) ~ "," ~ (here[1] + dj);
            near_cells[key] = 1;
            if (!contains(cells, key)) cells[key] = make_cell(here[0] + di, here[1] + dj, here[2]);
            # Cell centre: skip a kind's sites when the whole cell is beyond its load distance.
            var cc = to_local((here[0] + di + 0.5) * CELL_M / M_PER_DEG, (here[1] + dj + 0.5) * CELL_M / (M_PER_DEG * math.cos(here[2] * D2R)), 0);
            var cdist = math.sqrt((cc[0] - ac.pos[0]) * (cc[0] - ac.pos[0]) + (cc[1] - ac.pos[1]) * (cc[1] - ac.pos[1]));
            foreach (var kind; KINDS) {
                if (cdist - CELL_M * 0.71 > LOAD_M[kind]) {
                    foreach (var site; cells[key].sites[kind]) site.dist = cdist - CELL_M * 0.71;   # a lower bound
                    continue;
                }
                foreach (var site; cells[key].sites[kind]) {
                    var d = to_local(site.lat, site.lon, 0);
                    var dist = math.sqrt((d[0] - ac.pos[0]) * (d[0] - ac.pos[0]) + (d[1] - ac.pos[1]) * (d[1] - ac.pos[1]));
                    site.dist = dist;
                    if (dist <= LOAD_M[kind]) append(wanted, site);
                }
            }
        }
    # Forget cells far behind (they are rebuilt the same from their seed if you come back).
    foreach (var key; keys(cells)) if (!contains(near_cells, key)) delete(cells, key);
    # Sites that should no longer be flown: out of reach, or not occupied now (dusk, rain, slider).
    # A flock leaves only when all of it is more than 300 m from you, so none vanish in front of you.
    foreach (var sid; keys(sites_live)) {
        var gid = sites_live[sid];
        if (!contains(groups, gid)) { delete(sites_live, sid); continue; }
        var g = groups[gid];
        var gone = !contains(g, "site") or g.site.dist > UNLOAD_M[g.kind] or high;
        if (!gone and g.site.cls != nil and g.site.u >= site_p(g.site) * level[g.kind]) gone = group_nearest(gid, ac) > 300;
        if (gone) { stop_group(gid); delete(sites_live, sid); }
    }
    # What the scenery around you holds, for the Wildlife window and tests: sites in reach by habitat.
    var by_cls = {};
    foreach (var site; wanted) if (site.kind == "sparrow" and site.cls != nil)
        by_cls[site.cls] = (contains(by_cls, site.cls) ? by_cls[site.cls] : 0) + 1;
    foreach (var c; ["built", "open", "scrub", "wet", "forest", "water", "barren", "unknown"])
        setprop(ROOT ~ "/habitat/" ~ c, contains(by_cls, c) ? by_cls[c] : 0);
    if (high) return;
    # Start occupied sites in reach, nearest first.
    wanted = sort(wanted, func(a, b) { a.dist - b.dist });
    foreach (var site; wanted) {
        if (contains(sites_live, site.id)) continue;
        if (level[site.kind] <= 0) continue;   # none flying now (night, season, slider): no lookups
        if (!site_ready(site)) continue;
        if (site.u >= site_p(site) * level[site.kind]) continue;
        var gid = start_site(site, ac);
        if (gid == nil) continue;          # no free model slot: the nearer ones already have them
        groups[gid].site = site;
        sites_live[site.id] = gid;
    }
};

var place_swarm_local = func(pos, ground_m, radius_m, insects, demo) {
    var gid = new_group("swarm", pos, ground_m);
    groups[gid].demo = demo;
    var id = add_agent("swarm", gid, pos, [0, 0, 0]);
    if (id == nil) return nil;
    info[id].radius = radius_m;
    info[id].insects = insects;
    return id;
};
# Public: place a swarm (tests, demo). AGL in metres.
var place_swarm = func(lat, lon, agl_m, radius_m = 2.0, insects = 400) {
    if (anchor == nil) aircraft_state();
    var gm = geodinfo(lat, lon);
    var ground = gm == nil ? 0 : gm[0];
    return place_swarm_local(to_local(lat, lon, ground + agl_m), ground, radius_m, insects, 1);
};
# Public: place a sparrow flock (tests, demo).
var place_flock = func(lat, lon, agl_m, n = 8, heading_deg = 0, bird_name = nil) {
    if (anchor == nil) aircraft_state();
    var gm = geodinfo(lat, lon);
    var ground = gm == nil ? 0 : gm[0];
    var home = to_local(lat, lon, ground + agl_m);
    var gid = new_group("sparrow", home, ground);
    groups[gid].heading = heading_deg;
    groups[gid].demo = 1;
    groups[gid].bird = bird_for(lat, lon, rand(), month_now);
    if (bird_name != nil) foreach (var bb; BIRDS) if (bb.name == bird_name) groups[gid].bird = bb;
    var hd = heading_deg * D2R;
    for (var k = 0; k < n; k += 1)
        add_agent("sparrow", gid, [home[0] + uniform(-5, 5), home[1] + uniform(-5, 5), home[2] + uniform(-1, 1)],
                  [9 * math.sin(hd), 9 * math.cos(hd), 0]);
    return gid;
};

var remove_agent = func(id) {
    var keep = [];
    foreach (var a; agents) if (a.id != id) append(keep, a);
    agents = keep;
    if (contains(info, id)) { free_slot(info[id].kind, info[id].slot); delete(info, id); }
};
var clear_all = func {
    foreach (var a; agents) if (contains(info, a.id)) free_slot(info[a.id].kind, info[a.id].slot);
    agents = []; info = {}; groups = {}; sites_live = {};
    if (ground != nil) ground.clear_all();
    if (soaring != nil) soaring.clear_all();
    if (marine != nil) marine.clear_all();
    if (santa != nil) santa.clear_all();
};

# ---- behaviour: goal steering added to the flock kernel --------------------------------------------
var ac_now = nil;
var t_now = 0;
# Ground under a flying animal. It is sampled about once a second (geodinfo is a scene query), and a bird
# covers 10 m in that time, so on a slope the old sample can be a metre off by the next one: the slope seen
# between the last two samples carries the estimate along (at most 3 m either way).
var ground_sample = func(a, inf, h) {
    if (contains(inf, "gpos") and inf.gpos != nil) {
        var dx = a.pos[0] - inf.gpos[0]; var dy = a.pos[1] - inf.gpos[1];
        var d2 = dx * dx + dy * dy;
        inf.grad = d2 > 1 ? [dx * (h - inf.ground_m) / d2, dy * (h - inf.ground_m) / d2] : [0, 0];
    } else {
        inf.grad = [0, 0];
    }
    inf.ground_m = h; inf.gpos = [a.pos[0], a.pos[1]];
};
var ground_est = func(a, inf) {
    if (!contains(inf, "gpos") or inf.gpos == nil) return inf.ground_m;
    var e = inf.grad[0] * (a.pos[0] - inf.gpos[0]) + inf.grad[1] * (a.pos[1] - inf.gpos[1]);
    return inf.ground_m + (e > 3 ? 3 : (e < -3 ? -3 : e));
};

var goal_accel = func(a) {
    var inf = info[a.id];
    var g = groups[inf.group];
    var sp = SPECIES[inf.kind];
    var A = sp.limits.max_acceleration_mps2;
    var acc = [0, 0, 0];
    inf.escaping = 0;
    var wind = wind_now;
    var air = kernel.v_sub(a.vel, wind);
    if (inf.kind == "swarm") {
        # Hold station over the marker (home); in more wind than they can fly, they drift.
        var off = kernel.v_sub(g.home, a.pos);
        acc = kernel.v_sub(kernel.v_scale(off, 0.6), kernel.v_scale(a.vel, 1.2));
        return kernel.v_clamp(acc, A);
    }
    if (inf.kind == "dragonfly") {
        # Patrol a beat round the home point: circle with a slowly varying radius.
        var off = kernel.v_sub(a.pos, g.home);
        var r = math.sqrt(off[0] * off[0] + off[1] * off[1]) + 0.1;
        var tang = [-off[1] / r, off[0] / r, 0];
        var want = kernel.v_add(kernel.v_scale(tang, sp.cruise_mps), kernel.v_scale([off[0] / r, off[1] / r, 0], (12 - r) * 0.4));
        acc = kernel.v_scale(kernel.v_sub(want, kernel.v_sub(a.vel, [0, 0, 0])), 1.5);
    } else {
        # Sparrow: fly in the group's heading, which wanders, and come back if far from home.
        var hd = g.heading * D2R;
        var want = [sp.cruise_mps * math.sin(hd), sp.cruise_mps * math.cos(hd), 0];
        var off = kernel.v_sub(g.home, a.pos);
        var d = math.sqrt(off[0] * off[0] + off[1] * off[1]);
        # House sparrows keep to a small home range (a few hundred metres; estimate).
        if (d > 150) want = kernel.v_add(want, kernel.v_scale([off[0] / d, off[1] / d, 0], sp.cruise_mps * (d - 150) / 100));
        acc = kernel.v_sub(want, air);
        acc[2] = 0;
    }
    # Height band above the ground (the animal's ground sample), or above the treetops in forest.
    var agl = a.pos[2] - ground_est(a, inf);
    var band = agl - (contains(g, "canopy") ? g.canopy : 0);
    if (band < sp.agl[0]) acc[2] += (sp.agl[0] - band) * 2.0 - a.vel[2];
    elsif (band > sp.agl[1]) acc[2] += (sp.agl[1] - band) * 0.8 - a.vel[2];
    else acc[2] += -a.vel[2] * 0.5;
    # Escape: inside alert distance of a closing aircraft, turn away from its path and dive
    # (birds commonly dive). Alert distance does not grow with aircraft speed, so fast aircraft
    # often arrive before the bird can get out of the way (DeVault et al. 2015, PRSB 282:20142188).
    if (ac_now != nil and sp.alert_m > 0) {
        var rel = kernel.v_sub(a.pos, ac_now.pos);
        var dist = kernel.v_norm(rel);
        var close = -kernel.v_dot(rel, kernel.v_sub(ac_now.vel, a.vel)) / (dist + 1e-6);
        if (dist < sp.alert_m and close > 1.0) {
            var sideways = kernel.v_unit(kernel.v_cross(ac_now.vel, [0, 0, 1]));
            if (kernel.v_dot(sideways, rel) < 0) sideways = kernel.v_scale(sideways, -1);
            acc = kernel.v_add(kernel.v_scale(sideways, 2 * A), [0, 0, agl > 4 ? -1.0 * A : 0]);
            inf.escaping = 1;
        }
    }
    acc = kernel.v_clamp(acc, A);
    # Ground: close to it and going down, pull up with most of the available acceleration
    # (bounded like everything else, so it needs room: it starts at 1.5 x the stopping distance,
    # plus the drop over a far flock's 0.2 s step, which is drawn before the next step can react).
    if (a.vel[2] < 0 and agl < 0.5 - a.vel[2] * 2 * STEP + 1.5 * a.vel[2] * a.vel[2] / (2 * A)) {
        var up = 0.9 * A;
        var side = math.sqrt(kernel._max(0, A * A - up * up));
        var h = math.sqrt(acc[0] * acc[0] + acc[1] * acc[1]);
        acc = h > side ? [acc[0] * side / h, acc[1] * side / h, up] : [acc[0], acc[1], up];
    }
    return acc;
};

# ---- contacts --------------------------------------------------------------------------------------
var strike_n = props.globals.getNode(ROOT ~ "/strike", 1);
var insects_n = props.globals.getNode(ROOT ~ "/insects", 1);
var ac_radius = func { p("aircraft-radius-m", 5.5) };    # half-span of a PA-28; override per aircraft
var VERT_SQUASH = 3.0;   # the contact volume is an ellipsoid: full half-span across, a third of it up/down

var body_location = func(rel, ac) {
    # Where on the airframe, from the contact point in the aircraft's heading frame (no roll/pitch).
    var h = ac.hdg * D2R;
    var fwd = rel[0] * math.sin(h) + rel[1] * math.cos(h);
    var right = rel[0] * math.cos(h) - rel[1] * math.sin(h);
    var up = rel[2];
    if (math.abs(right) < 0.7 and fwd > -0.5) return (fwd > 1.2 or up < 0.3) ? "nose" : "windshield";
    if (right <= -0.7) return "left-wing";
    if (right >= 0.7) return "right-wing";
    return "fuselage";
};

var record_strike = func(a, rel, ac) {
    var inf = info[a.id];
    var v_rel = kernel.v_sub(ac.vel, a.vel);
    var vrel = kernel.v_norm(v_rel);
    var loc = body_location(rel, ac);
    var n = (strike_n.getValue("count") or 0) + 1;
    strike_n.setValues({
        "count": n,
        "last/species": inf.kind == "sparrow" ? inf.bird.latin : "Aeshna juncea",
        "last/common-name": inf.kind == "sparrow" ? inf.bird.name : "common hawker dragonfly",
        "last/mass-kg": a.mass_kg,
        "last/relative-speed-mps": vrel,
        "last/kinetic-energy-j": 0.5 * a.mass_kg * vrel * vrel,
        "last/location": loc,
        "last/time-sec": getprop("/sim/time/elapsed-sec"),
        "last/agl-m": ac.agl,
        "last/ias-kt": getprop("/velocities/airspeed-kt") or 0,
    });
    strike_n.getNode("signal", 1).setIntValue(n);   # listeners (strike package) watch this
    if (inf.kind == "sparrow") {
        logprint(LOG_INFO, sprintf("mga-wildlife: bird strike, %s, %s, %.0f m/s", inf.bird.name, loc, vrel));
        if (p("announce-strikes", 1)) gui.popupTip("Bird strike: " ~ inf.bird.name ~ " (" ~ loc ~ ")", 3);
    } elsif (loc == "windshield") {
        splats.add(1, 1);
    }
};

# Midge swarm crossing: count insects hit, and the windshield's share as splats.
# Insect density = n / swarm volume; windshield ~0.8 m^2 projected (PA-28 class), airframe
# frontal ~4.5 m^2 (ENGINEERING ESTIMATES for a light single).
var WINDSHIELD_M2 = 0.8;
var FRONTAL_M2 = 4.5;
var swarm_pass = func(a, ac_start, ac_end, ac_vel) {
    var inf = info[a.id];
    if (inf.insects <= 0) return;
    if (kernel.v_norm(ac_vel) < 1) return;
    # Length of the aircraft's path (its reference point, about the windshield) inside the swarm
    # during this step; insects hit = density x area swept x that length. Frame-rate independent:
    # a pass split over several steps adds up to the same count.
    var R = inf.radius;
    var p0 = kernel.v_sub(ac_start, a.pos);
    var d = kernel.v_sub(ac_end, ac_start);
    var aa = kernel.v_dot(d, d);
    var bb = 2 * kernel.v_dot(p0, d);
    var cc = kernel.v_dot(p0, p0) - R * R;
    var disc = bb * bb - 4 * aa * cc;
    if (disc <= 0) return;
    var root = math.sqrt(disc);
    var s0 = kernel._max(0, (-bb - root) / (2 * aa));
    var s1 = kernel._min(1, (-bb + root) / (2 * aa));
    if (s1 <= s0) return;
    var inside = (s1 - s0) * math.sqrt(aa);
    var density = inf.insects / (4.0 / 3.0 * math.pi * R * R * R);
    var airframe = int(density * FRONTAL_M2 * inside + rand());
    var windshield = int(density * WINDSHIELD_M2 * inside + rand());
    if (airframe > inf.insects) airframe = inf.insects;
    if (windshield > airframe) windshield = airframe;
    inf.insects -= airframe;
    if (!contains(inf, "counted")) {
        inf.counted = 1;
        insects_n.setValue("swarms-crossed", (insects_n.getValue("swarms-crossed") or 0) + 1);
    }
    insects_n.setValues({
        "hits-total": (insects_n.getValue("hits-total") or 0) + airframe,
        "windshield-total": (insects_n.getValue("windshield-total") or 0) + windshield,
    });
    if (windshield > 0) splats.add(windshield, 0);
    logprint(LOG_INFO, sprintf("mga-wildlife: through a midge swarm, %d insects hit, %d on the windshield", airframe, windshield));
};

# Small insects in the air: splats with no visible swarm (activity.aerial_insects).
# At full activity, low, at 50 m/s: about one windshield hit every 12 s (ENGINEERING ESTIMATE).
var AERIAL_RATE_PER_M = 1.0 / (12 * 50);
var aerial = func(ac, e, dt) {
    var speed = kernel.v_norm(ac.vel);
    if (speed < 10) return;
    var a = activity.aerial_insects(e.sun_el, e.rain, e.temp, e.month, ac.agl) * p("bug-density", 0.5) * 2;
    var expected = a * AERIAL_RATE_PER_M * speed * dt;
    if (rand() < expected) {
        splats.add(1, 0);
        insects_n.setValue("windshield-total", (insects_n.getValue("windshield-total") or 0) + 1);
    }
};

# ---- per-frame update ------------------------------------------------------------------------------
var wind_now = [0, 0, 0];
var cost_ms = 0;
var update = func {
    var t0 = systime();
    update_frame();
    # Nasal time this add-on takes per frame (smoothed), for the frame-rate budget on the board.
    cost_ms += ((systime() - t0) * 1000 - cost_ms) * 0.05;
    setprop(ROOT ~ "/update-ms", cost_ms);
};
var debug_id = "";
# The flock kernel runs at a fixed 10 steps a second, not every frame: behaviour is updated less often
# than the render loop (WILDLIFE-FLEET-ARCHITECTURE.md section 4), which keeps the Nasal cost on the
# ROCK 5B+ down. Between steps each animal is drawn at its last step position plus its velocity times
# the time since (no lag); the next step lands within a*h*h (8 cm for a sparrow) of that.
var STEP = 0.1;
var t_acc = 0;
var t_step = 0;            # sim time of the last kernel step
var in_step = 0;
var step_n = 0;
var update_frame = func {
    debug_id = p("debug-id", "");
    var dt = getprop("/sim/time/delta-sec") or 0;
    if (dt <= 0) return;                    # paused
    if (!p("enabled", 1)) {
        if (size(agents)) clear_all();
        else { if (ground != nil) ground.clear_all(); if (soaring != nil) soaring.clear_all(); if (marine != nil) marine.clear_all(); if (santa != nil) santa.clear_all(); }
        return;
    }
    t_now += dt;
    var ac = maybe_reanchor(aircraft_state());
    wind_now = wind_vector();
    ac_now = ac;
    t_acc += dt;
    if (t_acc > 1.0) t_acc = 1.0;           # after a long stall, don't try to catch up
    while (t_acc >= STEP) {
        t_acc -= STEP;
        kernel_step(ac_at(ac, t_acc));
    }
    view_update();
    foreach (var a; agents) { var inf = info[a.id]; draw(a, inf, t_now - inf.t_k, dt); }
    test_measure(dt);
    var e = last_env;
    if (e != nil) aerial(ac, e, dt);
    if (ground != nil) ground.update(ac, e, dt);
    if (soaring != nil) soaring.update(ac, e, dt);
    if (marine != nil) marine.update(ac, e, dt);
    if (santa != nil) santa.update(ac, dt);
};

# Where the aircraft was "back" seconds before this frame's sample. A slow frame holds several steps;
# each step gets the aircraft where it was at that step's time, so the swept contact tests cover the
# whole path flown in the frame, not its last tenth of a second over and over.
var ac_at = func(ac, back) {
    if (back <= 0) return ac;
    var r = {};
    foreach (var k; keys(ac)) r[k] = ac[k];
    r.pos = kernel.v_sub(ac.pos, kernel.v_scale(ac.vel, back));
    r.agl = ac.agl - ac.vel[2] * back;
    return r;
};

var last_env = nil;
var kernel_step = func(ac) {
    var e = env(ac);
    last_env = e;
    step_n += 1;
    t_step = t_now - t_acc;
    # Animals added during a step are due in this very step (their "last step" was one step ago);
    # added between steps (place_flock, place_swarm), they are due at the next one.
    in_step = 1;
    if (t_now >= t_spawn) { populate(ac, e); t_spawn = t_now + 0.5; }
    in_step = 0;
    foreach (var gid; keys(groups)) {
        var g = groups[gid];
        if (g.kind == "sparrow") g.heading = math.mod(g.heading + uniform(-25, 25) * STEP, 360);
    }
    # Ground under each animal, about once a second each, spread over the steps.
    forindex (var i; agents) {
        if (math.mod(step_n + i, 10) != 0) continue;
        var a = agents[i];
        var gg = to_geo(a.pos);
        var gi = geodinfo(gg[0], gg[1]);
        if (gi != nil) ground_sample(a, info[a.id], gi[0]);
    }
    # Level of detail: a flock more than FAR_M from you is stepped every other step with twice the
    # step time (5 a second, each exactly 0.2 s after its last; flocks fall on either step, so each
    # step carries about half of them). Whole flocks
    # go together, so a bird always steers by all its flock-mates. Swarms and dragonflies, which
    # only live close by, and near flocks get every step.
    var near = [];
    var far_due = [];
    var rest = [];
    var gfar = {};
    foreach (var gid; keys(groups)) gfar[gid] = groups[gid].kind == "sparrow" and !groups[gid].demo;
    foreach (var a; agents) {    # a flock is far only when every bird in it is beyond FAR_M
        var gid = info[a.id].group;
        if (gfar[gid] and kernel.v_norm(kernel.v_sub(a.pos, ac.pos)) <= FAR_M) gfar[gid] = 0;
    }
    foreach (var a; agents) {
        var gid = info[a.id].group;
        var waited = t_step - info[a.id].t_k;
        # A flock that comes near half-way through a far step finishes that step at its own length.
        if (waited >= 2 * STEP - 1e-6) append(far_due, a);
        elsif (!gfar[gid]) append(near, a);
        else append(rest, a);
    }
    var prev = {};
    var prev_end = {};
    var stepped = {};
    var moved = [];
    foreach (var set; [[near, STEP], [far_due, 2 * STEP]]) {
        var list = set[0];
        var h = set[1];
        if (!size(list)) continue;
        foreach (var a; list) {   # where draw() has it at this instant, including any correction still fading
            var inf = info[a.id];
            var since = t_step - inf.t_k;
            var fade = since < inf.h ? 1 - since / inf.h : 0;
            prev[a.id] = a.pos;
            prev_end[a.id] = kernel.v_add(kernel.v_add(a.pos, kernel.v_scale(a.vel, since)), kernel.v_scale(inf.corr, fade));
        }
        var next = kernel.advance_population(list, h, wind_now, LIMITS, CONFIGS, BUDGET, goal_accel);
        if (next == nil) {   # fail closed: nobody in this set moves this step
            setprop(ROOT ~ "/budget-exceeded", (getprop(ROOT ~ "/budget-exceeded") or 0) + 1);
            foreach (var a; list) append(moved, a);
            continue;
        }
        foreach (var a; next) {
            append(moved, a);
            stepped[a.id] = h;
            var inf = info[a.id];
            # Where it was drawn at this instant (its last step plus velocity) minus where the step
            # put it: at most a*h*h. draw() fades this out over the step, so the path has no jumps.
            inf.corr = inf.fresh ? [0, 0, 0] : kernel.v_sub(prev_end[a.id], a.pos);   # never drawn yet: nothing to blend
            inf.t_k = t_step;
            inf.h = h;
        }
    }
    foreach (var a; rest) append(moved, a);
    agents = moved;

    # Contacts with the aircraft (swept over the step), despawn.
    var gone = [];
    var R = ac_radius();
    var ac_start = kernel.v_sub(ac.pos, kernel.v_scale(ac.vel, STEP));
    var ac_moving = kernel.v_norm(ac.vel) > 5;
    foreach (var a; agents) {
        var inf = info[a.id];
        if (!contains(stepped, a.id)) continue;   # not stepped this time (far flock)
        var rel = kernel.v_sub(a.pos, ac.pos);
        var flat = math.sqrt(rel[0] * rel[0] + rel[1] * rel[1]);
        # Ambient animals go when far away or when you climb above where they live; placed (demo
        # or test) animals stay until you are 2.5 km away.
        var far = flat > 2500 or (!groups[inf.group].demo and ac.agl > SPAWN_ABOVE_AGL_M + 200);
        if (far) { append(gone, a.id); continue; }
        if (inf.kind == "swarm") {
            swarm_pass(a, ac_start, ac.pos, ac.vel);
            if (inf.insects <= 0) append(gone, a.id);
        } elsif (ac_moving and stepped[a.id] == STEP) {   # far flocks (over 200 m) can't be reached in a step
            # Swept test over the step, in a space squashed vertically so the contact volume is an
            # ellipsoid (full half-span across, a third of it up and down). A parked aircraft is
            # an obstacle the birds see and avoid; only a moving one can be struck.
            var sq = func(v) { [v[0], v[1], v[2] * VERT_SQUASH] };
            var bird_vel = kernel.v_scale(kernel.v_sub(a.pos, prev[a.id]), 1 / STEP);
            var t = kernel.swept_contact_time([0, 0, 0], sq(kernel.v_sub(prev[a.id], ac_start)),
                                              sq(ac.vel), sq(bird_vel), R, inf.radius * VERT_SQUASH, STEP);
            if (t != nil) { record_strike(a, rel, ac); append(gone, a.id); }
        }
        if (a.id == debug_id) logprint(LOG_ALERT, sprintf("mga-wildlife-debug: %.5f %.6f %.6f %.6f %.6f %.6f %.6f %d",
            t_step, a.pos[0], a.pos[1], a.pos[2], a.vel[0], a.vel[1], a.vel[2], inf.escaping));
    }
    foreach (var id; gone) remove_agent(id);
    foreach (var gid; keys(groups)) {
        var any = 0;
        foreach (var a; agents) if (info[a.id].group == gid) { any = 1; break; }
        if (!any) delete(groups, gid);
    }
    setprop(ROOT ~ "/count/sparrow", count("sparrow"));
    setprop(ROOT ~ "/count/swarm", count("swarm"));
    setprop(ROOT ~ "/count/dragonfly", count("dragonfly"));
};

var LIMITS = {};
var CONFIGS = {};
foreach (var k; keys(SPECIES)) { LIMITS[k] = SPECIES[k].limits; CONFIGS[k] = SPECIES[k].config; }

# Eye-scale. A screen pixel at FlightGear's 55 degree view on a 1920-pixel window is about 1.7 minutes
# of arc, coarser than the eye (about 1 minute), so a small bird a few hundred metres away, which a
# pilot sees as a dark dot, falls between pixels and vanishes. A far bird is drawn no smaller than
# EYE_PX pixels long, up to EYE_MAX times its size; close in it is its real size. Past about 500 m a
# 15 cm bird is under about 1 minute of arc, where the eye loses it even against the sky, so the model
# stops drawing at 550 m (range in tools/build_models.py).
var EYE_PX = 2.0;
var EYE_MAX = 4.0;
var BIRD_LEN_M = 0.15;
var view_pos = nil;       # viewer position in the local frame, once a frame
var px_rad = 5e-4;        # one screen pixel in radians, once a frame
var view_update = func {
    var vlat = getprop("/sim/current-view/viewer-lat-deg");
    var vlon = getprop("/sim/current-view/viewer-lon-deg");
    var vel = getprop("/sim/current-view/viewer-elev-ft");
    view_pos = (vlat == nil or vlon == nil or vel == nil) ? nil : to_local(vlat, vlon, vel * FT);
    var fov = num_or(getprop("/sim/current-view/field-of-view"), 55);
    var w = num_or(getprop("/sim/startup/xsize"), 1920);
    if (w < 100) w = 1920;
    px_rad = fov * D2R / w;
};
# The bird's own size (1 = the model) times what keeps a far one the dot an eye would see.
var eye_scale = func(g, size = 1) {
    if (view_pos == nil) return size;
    var p = to_local(g[0], g[1], g[2]);
    var d = kernel.v_norm(kernel.v_sub(p, view_pos));
    var s = d * EYE_PX * px_rad / (BIRD_LEN_M * size);
    return size * (s < 1 ? 1 : (s > EYE_MAX ? EYE_MAX : s));
};

var draw = func(a, inf, since, dt) {
    var s = slot_root(inf.kind, inf.slot);
    var v = a.vel;
    var fade = since < inf.h ? 1 - since / inf.h : 0;
    inf.fresh = 0;                          # drawn now: from here on, steps blend from where it was drawn
    var g = to_geo(kernel.v_add(kernel.v_add(a.pos, kernel.v_scale(v, since)), kernel.v_scale(inf.corr, fade)));
    var hs = math.sqrt(v[0] * v[0] + v[1] * v[1]);
    var node = props.globals.getNode(s);
    if (inf.kind != "swarm") {
        var hdg = hs > 0.2 ? math.atan2(v[0], v[1]) * R2D : inf.hdg;
        var dh = math.mod(hdg - inf.hdg + 540, 360) - 180;
        var rate = dt > 0 ? dh / dt * D2R : 0;
        inf.hdg = hdg;
        # Coordinated-turn bank, smoothed: tan(bank) = V * turn rate / g.
        var bank = math.atan2(hs * rate, 9.81) * R2D;
        if (bank > 70) bank = 70; if (bank < -70) bank = -70;
        inf.bank += (bank - inf.bank) * kernel._min(1, dt * 8);
        node.setValues({ "heading-deg": hdg, "pitch-deg": math.atan2(v[2], hs + 0.01) * R2D,
                         "roll-deg": inf.bank });
        if (inf.kind == "sparrow") node.setValue("eye-scale", eye_scale(g, inf.size));
        wings(node, inf, a);
    } else {
        node.setValue("heading-deg", 0);
        node.setValue("scale", inf.radius);
        jitter(node, inf);
    }
    node.setValues({ "latitude-deg": g[0], "longitude-deg": g[1], "elevation-ft": g[2] / FT, "visible": 1,
                     "id": a.id, "t": t_now });
    if (inf.k_step != inf.t_k) {
        # Kernel-step samples for the bench probe's acceleration check: each step's position once,
        # stamped with that step's time (a far flock's first one comes before its first step).
        inf.k_step = inf.t_k;
        var k = to_geo(a.pos);
        node.setValues({ "k-lat": k[0], "k-lon": k[1], "k-alt-m": k[2], "k-t": inf.t_k, "k-h": inf.h });
    }
};

var wings = func(node, inf, a) {
    var sp = SPECIES[inf.kind];
    var t = t_now + inf.phase * 10;
    if (inf.kind == "sparrow") {
        # Flap-bounding: a burst of wingbeats, then wings folded for a short ballistic bound.
        var cycle = sp.flap_s + sp.bound_s;
        var climbing = a.vel[2] > 0.5 or inf.escaping;
        var in_bound = !climbing and math.mod(t, cycle) > sp.flap_s;
        var stroke = in_bound ? -75 : 45 * math.sin(2 * math.pi * sp.flap_hz * t) + 5;
        # Positive stroke = wing up. The model's right wing turns the other way about its axis.
        node.setValue("wing-left/stroke-angle-deg", stroke);
        node.setValue("wing-right/stroke-angle-deg", -stroke);
        node.setValue("wing-left/pitch-angle-deg", in_bound ? 0 : 10 * math.cos(2 * math.pi * sp.flap_hz * t));
        node.setValue("wing-right/pitch-angle-deg", in_bound ? 0 : 10 * math.cos(2 * math.pi * sp.flap_hz * t));
    } else {
        # Dragonfly: 36 Hz, 34.5 deg half-range about the mean flapping angle, hindwings lead
        # the forewings by 180 deg (Norberg hovering kinematics, species-profiles.json).
        var ph = 2 * math.pi * sp.flap_hz * t;
        var fore = 5.5 + 34.5 * math.sin(ph);
        var hind = 17.5 + 34.5 * math.sin(ph + math.pi);
        node.setValue("fore-wing-left/stroke-angle-deg", fore);
        node.setValue("fore-wing-right/stroke-angle-deg", -fore);
        node.setValue("hind-wing-left/stroke-angle-deg", hind);
        node.setValue("hind-wing-right/stroke-angle-deg", -hind);
    }
};

var jitter = func(node, inf) {
    # Midges dart about inside the swarm; four groups wander independently (a few cm per frame).
    for (var g = 0; g < 4; g += 1) {
        var t = t_now * (1.3 + g * 0.37) + inf.phase * 7 + g;
        node.setValue("g" ~ g ~ "-x", 0.25 * math.sin(t * 2.1) + 0.1 * math.sin(t * 7.7));
        node.setValue("g" ~ g ~ "-y", 0.25 * math.cos(t * 1.7) + 0.1 * math.cos(t * 6.3));
        node.setValue("g" ~ g ~ "-z", 0.2 * math.sin(t * 2.9 + 1));
    }
};

var start = func(base) {
    basePath = base;
    if (timer != nil) timer.stop();
    timer = maketimer(0, update);
    timer.simulatedTime = 0;
    timer.start();
};
