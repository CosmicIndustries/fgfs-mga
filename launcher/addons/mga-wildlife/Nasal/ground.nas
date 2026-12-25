# mga-wildlife ground animals: white-tailed deer, coyotes, feral hogs, wild turkeys, eastern cottontails and
# southern leopard frogs near your aircraft
# (fgfs-mga, GPL-2.0-or-later), 2026-12-24. Loaded into namespace mgaWildlife_ground after wildlife.nas;
# wildlife.nas calls update() every frame and shift() when its local frame re-centres.
#
# Where and how many (densities per km2 of habitat; the habitat comes from the scenery material under
# each site, as for the birds):
#  - Deer: about 19.5 per square mile (7.5 per km2) is the south-eastern Coastal Plain average (Jones
#    Center at Ichauway, "Coastal Plain Whitetails"); spread here as 9 in forest and scrub, 6 in open
#    and wet ground, under 1 in towns. In December does keep in small family groups and bucks still
#    carry antlers (Georgia bucks drop them from January).
#  - Coyotes: about one per square mile (0.5 per km2) in south Georgia (UGA Warnell camera and howl
#    survey, 2025: 45 to 50 coyotes per 38 square miles); alone or in pairs.
#  - Feral hogs: in all of Georgia's counties (GA DNR); 200,000 to 600,000 in Georgia (UGA Extension, 2020),
#    1.3 to 4.0 per km2 over the state's 149,000 km2 of land; the middle, 2.7 per km2, is used. How they
#    split by habitat (more in forest and wet ground, fewer in open fields, none in towns) is an ESTIMATE. Sounders of sows and young, 3 to 12; out mostly at
#    night and twilight. Up to about 13 m/s running (ESTIMATE).
#  - Wild turkeys: 250,000 to 300,000 in Georgia (NWTF, 2025), about 1.8 per km2 over the state's land;
#    spread here as 3 in open ground and 2 to 2.5 in forest and scrub. Winter flocks of 4 to 15 feed in
#    fields by day and roost in trees at night. A close, fast aircraft flushes them: they run, and some
#    take off low for a few hundred metres (FAA hazard rank 15th). Flock sizes, flush distance and flight
#    are ESTIMATES.
#  - Eastern cottontails: the most common rabbit in Georgia, in every county; out mostly from dusk till
#    dawn; home ranges of 4 to 13 acres (Georgia DNR rabbit fact sheet). Densities of 0.46 to 8.09 per
#    acre have been estimated (Chapman and Litvaitis 2003, as cited in USDA APHIS Wildlife Services'
#    2019 Delaware mammal EA); 8 per acre is the local, island or enclosure top (US Forest Service FEIS),
#    and Georgia's numbers have fallen since the 1960s (GA DNR), so the low end, 0.46 per acre (114 per
#    km2), is used for open and brushy ground. Fewer in closed forest, wet ground and towns is an ESTIMATE.
#    They sit tight, then dart off in a zigzag at up to about 8 m/s (ESTIMATE); flush distance ESTIMATE.
#    175 reported strikes with US civil aircraft, 1990-2020 (FAA/USDA "Wildlife Strikes to Civil Aircraft").
#  - Easter Sunday (Western, the sim's local date): a few cottontails leave giant painted eggs in the
#    grass beside the nearest runway, when mga-seasons' Holiday moon is set to Denominational (Easter is a
#    holy day). Not real, the user's holiday joke, like the turkeys' hats.
#  - Southern leopard frogs: wet ground and ditches, out on mild nights; in the South they breed in
#    winter. The density near water is an ESTIMATE; only the few within 70 m are kept.
# When: deer at dawn and dusk most of all (crepuscular), some at night, few in the open at midday;
# coyotes mostly at night and twilight. These curves are ENGINEERING ESTIMATES of the documented
# patterns, not measured activity data for KEZM.
# Escape: white-tailed deer facing an approaching vehicle flee at a median of 40% of the distance at
# which the approach started, whatever its speed (Blackwell, Seamans and DeVault 2014, PLOS ONE
# 9:e109988), and their direction is unpredictable; some bolt across the path. Coyotes flee sooner.
# Fences: real ones only, from OpenStreetMap (fgfs-mga-fences writes the file); a fence 3 m (10 ft) or
# taller keeps deer out (FAA wildlife-fence guidance), an 8 ft chain-link one mostly does; lower fences
# they jump. Chain-link, mesh and walls keep coyotes out; wire and rail farm fences don't. Gates are gaps.
#
# Contacts with the aircraft on the ground roll, takeoff and landing are recorded like bird strikes,
# under /sim/mga-wildlife/strike (the strike package reads them). Nothing of the aircraft is changed.

var W = nil;
var ROOT = "/sim/mga-wildlife";
var KINDS = ["deer", "coyote", "frog", "hog", "turkey", "rabbit"];

var SP = {
    "deer": {
        density: { forest: 9, scrub: 9, open: 6, wet: 6, barren: 1, built: 0.5, water: 0, unknown: 7.5 },
        group: [1, 4], sites: 2, load: 900, unload: 1150, keep: 450, home_r: 120,
        walk: 1.2, trot: 3.5, run: 13.0, accel: 6.0, turn: 140,     # run: up to about 30 mph (estimate)
        height: 0.95, mass: 55, name: "white-tailed deer", latin: "Odocoileus virginianus",
        notice: [200, 500], fid: [0.2, 0.6], walk_stride: 1.2, gallop_v: 3.0,
        cross_chance: 0.2,
    },
    "coyote": {
        density: { forest: 0.5, scrub: 0.5, open: 0.5, wet: 0.5, barren: 0.4, built: 0.2, water: 0, unknown: 0.5 },
        group: [1, 2], sites: 1, load: 800, unload: 1000, keep: 350, home_r: 250,
        walk: 1.4, trot: 3.8, run: 15.0, accel: 8.0, turn: 160,
        height: 0.6, mass: 14, name: "coyote", latin: "Canis latrans",
        notice: [150, 350], fid: [0.4, 0.8], walk_stride: 1.0, gallop_v: 2.8,
        cross_chance: 0.05,
    },
    "hog": {
        density: { forest: 3.2, scrub: 3.2, open: 2.0, wet: 4.0, barren: 0.4, built: 0.1, water: 0, unknown: 2.7 },
        group: [3, 12], sites: 1, load: 700, unload: 900, keep: 350, home_r: 300,
        walk: 1.0, trot: 3.0, run: 13.0, accel: 6.0, turn: 160,
        height: 0.65, mass: 60, name: "feral hog", latin: "Sus scrofa",
        notice: [100, 250], fid: [0.3, 0.7], cross_chance: 0.1,
        legs: ["fl", "fr", "hl", "hr"], stride: [0.5, 0.18], hip: [18, 26, 40], knee: [25, 40, 60],
    },
    "turkey": {
        density: { open: 3.0, forest: 2.0, scrub: 2.5, wet: 1.0, barren: 0.5, built: 0.2, water: 0, unknown: 1.8 },
        group: [4, 15], sites: 1, load: 600, unload: 800, keep: 300, home_r: 200,
        walk: 0.9, trot: 2.5, run: 10.0, accel: 6.0, turn: 220,
        height: 0.9, mass: 6.0, name: "wild turkey", latin: "Meleagris gallopavo",
        notice: [80, 200], fid: [0.4, 0.8], cross_chance: 0.05, flush: 0.4,
        legs: ["l", "r"], stride: [0.35, 0.12], hip: [25, 35, 50], knee: [30, 45, 70],
    },
    "rabbit": {
        # 114 per km2 = 0.46 per acre, the low end of the published range (see the top); the split is an ESTIMATE
        density: { open: 114, scrub: 114, forest: 28, wet: 34, barren: 10, built: 57, water: 0, unknown: 57 },
        group: [1, 2], sites: 4, load: 320, unload: 400, keep: 220, home_r: 25,
        walk: 0.6, trot: 2.5, run: 8.0, accel: 12.0, turn: 360,
        height: 0.22, mass: 1.3, name: "eastern cottontail", latin: "Sylvilagus floridanus",
        notice: [25, 70], fid: [0.25, 0.6], cross_chance: 0.25,
        legs: ["fl", "fr", "hl", "hr"], stride: [0.3, 0.25], hip: [30, 45, 60], knee: [30, 45, 60],
    },
    "frog": {
        density: { wet: 2500, water: 0, open: 25, barren: 5, built: 2, forest: 10, scrub: 10, unknown: 10 },
        group: [1, 1], sites: 4, load: 70, unload: 90, keep: 30, home_r: 6,
        height: 0.03, mass: 0.03, name: "southern leopard frog", latin: "Lithobates sphenocephalus",
    },
};
var FROG_MONTH = [0.6, 0.9, 1, 1, 1, 0.9, 0.8, 0.8, 0.8, 0.8, 0.6, 0.5];

var agents = [];
var groups = {};
var sites_live = {};
var next_id = 0;
var t_pop = 0;

# ---- holidays (the user's Easter eggs, by the sim's local date) ----------------------------------------------
# December 24: one deer in each herd has a glowing red nose. It goes with mga-seasons' own red nose and its
# switch, Seasons > Red nose on / off (/sim/mga-seasons/red-nose/enabled; on when never set).
# Thanksgiving (US, the fourth Thursday of November): every wild turkey wears a pilgrim hat and is pardoned,
# so a turkey in the aircraft's path that day is not a strike.
var xmas_eve = 0;
var thanksgiving = 0;
var DAYS_IN = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
var leap = func(y) { math.mod(y, 4) == 0 and (math.mod(y, 100) != 0 or math.mod(y, 400) == 0) };
# sim local [year, month, day] from FlightGear's UTC date and /sim/time/local-offset (as mga-seasons does it)
var local_date = func(y, m, d, utc_day_sec, offset) {
    var t = utc_day_sec + offset;
    var dim = func(mm) { mm == 2 and leap(y) ? 29 : DAYS_IN[mm - 1] };
    if (t < 0) {
        d -= 1;
        if (d < 1) { m -= 1; if (m < 1) { m = 12; y -= 1; } d = dim(m); }
    } elsif (t >= 86400) {
        d += 1;
        if (d > dim(m)) { d = 1; m += 1; if (m > 12) { m = 1; y += 1; } }
    }
    return [y, m, d];
};
# day of the week, 0 = Sunday (Sakamoto's method)
var weekday = func(y, m, d) {
    var T = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4];
    if (m < 3) y -= 1;
    return math.mod(y + int(y / 4) - int(y / 100) + int(y / 400) + T[m - 1] + d, 7);
};
var is_thanksgiving = func(y, m, d) { m == 11 and d >= 22 and d <= 28 and weekday(y, m, d) == 4 };
# Western (Gregorian) Easter Sunday: the anonymous Gregorian computus (Meeus). Returns [month, day].
var easter = func(y) {
    var a = math.mod(y, 19); var b = int(y / 100); var c = math.mod(y, 100);
    var d = int(b / 4); var e = math.mod(b, 4); var f = int((b + 8) / 25); var g = int((b - f + 1) / 3);
    var h = math.mod(19 * a + b - d - g + 15, 30); var i = int(c / 4); var k = math.mod(c, 4);
    var l = math.mod(32 + 2 * e + 2 * i - h - k, 7); var m = int((a + 11 * h + 22 * l) / 451);
    var n = h + l - 7 * m + 114;
    return [int(n / 31), math.mod(n, 31) + 1];
};
var is_easter = func(y, m, d) { var e = easter(y); m == e[0] and d == e[1] };
var easter_day = 0;
var check_holidays = func {
    var ymd = local_date(getprop("/sim/time/utc/year") or 2000, getprop("/sim/time/utc/month") or 1,
                         getprop("/sim/time/utc/day") or 1, getprop("/sim/time/utc/day-seconds") or 0,
                         getprop("/sim/time/local-offset") or 0);
    var nose_on = getprop("/sim/mga-seasons/red-nose/enabled");
    xmas_eve = (nose_on == nil or nose_on) and ymd[1] == 12 and ymd[2] == 24;
    var tg = is_thanksgiving(ymd[0], ymd[1], ymd[2]);
    if (xmas_eve and !getprop(ROOT ~ "/holiday/red-noses")) logprint(LOG_INFO, "mga-wildlife: holiday december-24 (red noses)");
    if (tg and !thanksgiving) logprint(LOG_INFO, "mga-wildlife: holiday thanksgiving (hats, pardons)");
    thanksgiving = tg;
    # Easter is a holy day, so the eggs go with mga-seasons' Holiday moon setting: only in Denominational
    # (the user's setting "for respects"; Non-denominational, the default, and Holiday moon off show none).
    # Thanksgiving is a civic day and the red noses follow mga-seasons' own Red nose switch, as its nose
    # does, so neither depends on that setting. /sim/mga-wildlife/
    # easter-eggs = 0 turns them off in any setting.
    var eggs_on = getprop(ROOT ~ "/easter-eggs");
    var hm_on = getprop("/sim/mga-seasons/holiday-moon/enabled");
    var denom = (hm_on == nil or hm_on) and getprop("/sim/mga-seasons/holiday-moon/mode") == "denominational";
    var ed = (eggs_on == nil or eggs_on) and denom and is_easter(ymd[0], ymd[1], ymd[2]);
    if (ed and !easter_day) logprint(LOG_INFO, "mga-wildlife: holiday easter (giant eggs beside the runway)");
    easter_day = ed;
    setprop(ROOT ~ "/holiday/easter", easter_day);
    setprop(ROOT ~ "/holiday/red-noses", xmas_eve);
    setprop(ROOT ~ "/holiday/thanksgiving", thanksgiving);
};
var t_now = 0;
var frame_n = 0;
var fled = 0;
var flushed = 0;
var lit_noticed = 0;             # animals that have run from the aircraft this flight

var clamp01 = func(x) { x < 0 ? 0 : (x > 1 ? 1 : x) };
var ramp = func(x, a, b) { var t = clamp01((x - a) / (b - a)); return t * t * (3 - 2 * t); };
var bell = func(x, c, w) { var d = (x - c) / w; return math.exp(-d * d); };
var max3 = func(a, b, c) { var m = a > b ? a : b; return m > c ? m : c; };
var angdiff = func(a, b) { math.mod(a - b + 540, 360) - 180 };

# ---- where they live at all ----------------------------------------------------------------------------
# Rough native ranges (boxes, ENGINEERING ESTIMATES from range maps): none of the three lives in Hawaii
# or outside the Americas, and the southern leopard frog is a south-eastern US frog.
var in_range = func(kind, lat, lon) {
    if (lon > -50 or lon < -170) return 0;
    if (lat < 30 and lon < -140) return 0;                 # Hawaii and the open Pacific
    if (kind == "deer") return lat > 8 and lat < 60 and lon > -130;
    if (kind == "coyote") return lat > 8 and lat < 70;
    if (kind == "hog") return (lat > 25 and lat < 40 and lon > -125 and lon < -74)     # APHIS feral swine map, roughly
        or (lat > 18.5 and lat < 22.5 and lon > -160.5 and lon < -154.5);              # and every main Hawaiian island
    if (kind == "turkey") return lat > 18 and lat < 50 and lon > -125 and lon < -65;
    if (kind == "rabbit") return lat > 5 and lat < 50 and lon > -112 and lon < -64      # eastern North America to
        and !(lat > 33 and lon < -104);                                                  # Central America, roughly
    return lat > 25 and lat < 41 and lon > -100 and lon < -73;
};
var range_lat = 0; var range_lon = 0;

# ---- when they are out ---------------------------------------------------------------------------------
var activity = func(kind, e) {
    if (!in_range(kind, range_lat, range_lon)) return 0;
    if (kind == "deer") return max3(bell(e.sun_el, -3, 9), 0.4 * (1 - ramp(e.sun_el, -10, 0)), 0.08);
    if (kind == "coyote") return max3(bell(e.sun_el, -6, 10), 0.8 * (1 - ramp(e.sun_el, -12, -4)), 0.1);
    if (kind == "hog") return max3(bell(e.sun_el, -4, 8), 0.9 * (1 - ramp(e.sun_el, -10, 0)), e.temp < 15 ? 0.3 : 0.12);
    if (kind == "turkey") return ramp(e.sun_el, -3, 6) * (1 - 0.3 * bell(e.sun_el, 50, 15));   # on the roost at night
    if (kind == "rabbit") return max3(bell(e.sun_el, -4, 9), 0.85 * (1 - ramp(e.sun_el, -10, 0)), 0.15);   # dusk till dawn
    var m = int(e.month);
    var month = (m >= 1 and m <= 12) ? FROG_MONTH[m - 1] : 1;
    return clamp01((1 - ramp(e.sun_el, -8, 0)) * ramp(e.temp, 7, 14) * month * (0.6 + 0.4 * clamp01(e.rain * 4)));
};

# ---- fences (real ones, from OpenStreetMap) ----------------------------------------------------------
# File lines: F <type> <height_m> <deer 0/1> <coyote 0/1> lat lon lat lon ...   (# comments)
var fences = [];          # { kind, h, deer, coyote, pts: [[lat, lon], ...] }
var fence_segs = {};      # bucket "i,j" -> [ [x0, y0, x1, y1, fence], ... ] in the local frame
var fence_anchor = nil;
var BUCKET_M = 100.0;
var fence_note = "no fence file";
var fence_models = [];    # drawn pieces: { path, lat, lon, elev (nan: find the ground), placed }
# Put the drawn fence pieces in the scene (once each; a piece with no ground height waits for its scenery).
var place_fence_models = func {
    var left = 0;
    foreach (var fm; fence_models) {
        if (fm.placed) continue;
        var elev = fm.elev;
        if (elev == nil or elev != elev) {          # nan
            var gi = geodinfo(fm.lat, fm.lon);
            if (gi == nil) { left += 1; continue; }
            elev = gi[0];
        }
        var models = props.globals.getNode("/models", 1);
        var j = 0;
        while (models.getChild("model", j, 0) != nil) j += 1;
        var m = models.getChild("model", j, 1);
        m.setValues({ "path": fm.path, "latitude-deg": fm.lat, "longitude-deg": fm.lon,
                      "elevation-ft": elev / 0.3048, "heading-deg": 0, "pitch-deg": 0, "roll-deg": 0 });
        m.getNode("load", 1).remove();
        fm.placed = 1;
    }
    return left;
};
var fence_models_left = 1;
var load_fences = func {
    var path = getprop(ROOT ~ "/fence-file");
    if (path == nil or path == "") { fence_note = "no fence data this flight"; return; }
    var text = nil;
    call(func { text = io.readfile(path); }, [], nil, nil, var err = []);
    if (text == nil or size(err)) {
        fence_note = "fence file not readable";
        logprint(LOG_WARN, "mga-wildlife: fence file not readable: " ~ path ~ (size(err) ? " (" ~ err[0] ~ ")" : ""));
        return;
    }
    var n = 0;
    foreach (var line; split("\n", text)) {
        if (size(line) > 2 and substr(line, 0, 2) == "M ") {
            var m = split(" ", line);
            if (size(m) >= 5) append(fence_models, { path: m[1], lat: num(m[2]), lon: num(m[3]), elev: num(m[4]), placed: 0 });
            continue;
        }
        if (size(line) < 2 or substr(line, 0, 1) != "F") continue;
        var f = split(" ", line);
        if (size(f) < 10) continue;
        var pts = [];
        for (var k = 5; k + 1 < size(f); k += 2) append(pts, [num(f[k]), num(f[k + 1])]);
        append(fences, { kind: f[1], h: num(f[2]), deer: num(f[3]), coyote: num(f[4]), pts: pts });
        n += 1;
    }
    fence_note = n ~ " fence lines from OpenStreetMap";
    var src = getprop(ROOT ~ "/fence-source");
    if (src != nil and src != "") fence_note ~= " (" ~ src ~ ")";
    logprint(LOG_INFO, "mga-wildlife: " ~ fence_note);
};
var bucket_key = func(x, y) { int(math.floor(x / BUCKET_M)) ~ "," ~ int(math.floor(y / BUCKET_M)) };
var index_fences = func {
    fence_segs = {};
    fence_anchor = W.anchor;
    foreach (var f; fences) {
        for (var k = 0; k + 1 < size(f.pts); k += 1) {
            var a = W.to_local(f.pts[k][0], f.pts[k][1], 0);
            var b = W.to_local(f.pts[k + 1][0], f.pts[k + 1][1], 0);
            var seg = [a[0], a[1], b[0], b[1], f];
            # every bucket the segment's box touches
            var i0 = math.floor((a[0] < b[0] ? a[0] : b[0]) / BUCKET_M); var i1 = math.floor((a[0] > b[0] ? a[0] : b[0]) / BUCKET_M);
            var j0 = math.floor((a[1] < b[1] ? a[1] : b[1]) / BUCKET_M); var j1 = math.floor((a[1] > b[1] ? a[1] : b[1]) / BUCKET_M);
            if ((i1 - i0 + 1) * (j1 - j0 + 1) > 400) continue;     # a stray long segment: skip
            for (var i = i0; i <= i1; i += 1)
                for (var j = j0; j <= j1; j += 1) {
                    var key = int(i) ~ "," ~ int(j);
                    if (!contains(fence_segs, key)) fence_segs[key] = [];
                    append(fence_segs[key], seg);
                }
        }
    }
};
var crosses = func(ax, ay, bx, by, s) {
    var d1x = bx - ax; var d1y = by - ay;
    var d2x = s[2] - s[0]; var d2y = s[3] - s[1];
    var den = d1x * d2y - d1y * d2x;
    if (math.abs(den) < 1e-9) return 0;
    var t = ((s[0] - ax) * d2y - (s[1] - ay) * d2x) / den;
    var u = ((s[0] - ax) * d1y - (s[1] - ay) * d1x) / den;
    return t >= 0 and t <= 1 and u >= 0 and u <= 1;
};
# The fence segment this move would cross, if this animal can't get over or through it, else nil.
var fence_block = func(a, nx, ny) {
    if (!size(fences) or a.kind == "frog") return nil;
    var key = bucket_key(nx, ny);
    if (!contains(fence_segs, key)) return nil;
    foreach (var s; fence_segs[key]) {
        if (!crosses(a.pos[0], a.pos[1], nx, ny, s)) continue;
        var f = s[4];
        if (a.kind == "deer") {
            if (f.deer) {
                # An 8-10 ft fence keeps most deer out; a frightened one sometimes clears it.
                if (f.h < 3.0 and a.state == "flee" and W.rand() < 0.05) { a.jump_t = 0.7; return nil; }
                return s;
            }
            a.jump_t = 0.7;            # a low or farm fence: jumped
            return nil;
        }
        if (f.coyote) return s;
        return nil;
    }
    return nil;
};

# ---- spawning ------------------------------------------------------------------------------------------
var sites_for = {};     # cell key -> { kind: [site...] }
var make_sites = func(i, j, lat0) {
    var kx = W.M_PER_DEG * math.cos(lat0 * D2R);
    var out = {};
    var salt = 11;
    foreach (var kind; KINDS) {
        var r = W.cell_rng(i, j, salt);
        salt += 1;
        var list = [];
        for (var k = 0; k < SP[kind].sites; k += 1) {
            var lat = (i + r()) * W.CELL_M / W.M_PER_DEG;
            var lon = (j + r()) * W.CELL_M / kx;
            append(list, { id: kind ~ ":" ~ i ~ ":" ~ j ~ ":" ~ k, kind: kind, lat: lat, lon: lon,
                           u: r(), size_u: r(), cls: nil, ground: 0 });
        }
        out[kind] = list;
    }
    return out;
};
var group_mean = func(kind) { (SP[kind].group[0] + SP[kind].group[1]) / 2 };
var site_p = func(site, level) {
    var d = SP[site.kind].density[site.cls];
    if (d == nil) d = SP[site.kind].density["unknown"];
    return level * d * W.CELL_M * W.CELL_M / 1e6 / group_mean(site.kind) / SP[site.kind].sites;
};
var geo_budget = 0;
var site_ready = func(site) {
    if (site.cls != nil) return 1;
    if (geo_budget <= 0) return 0;
    geo_budget -= 1;
    var gi = geodinfo(site.lat, site.lon);
    if (gi == nil) return 0;
    var mat = (gi[1] != nil and gi[1].names != nil and size(gi[1].names)) ? gi[1].names[0] : "";
    site.cls = W.activity.habitat_class(mat);
    site.ground = gi[0];
    return 1;
};
var add_animal = func(kind, gid, pos, hdg) {
    var slot = W.take_slot(kind);
    if (slot == nil) return nil;
    next_id += 1;
    var sp = SP[kind];
    var a = { id: kind ~ "-" ~ next_id, kind: kind, slot: slot, gid: gid, pos: pos, speed: 0, hdg: hdg,
              want_speed: 0, want_hdg: hdg, state: kind == "coyote" ? "roam" : "graze", t_state: W.uniform(1, 6),
              ground: pos[2], t_ground: 0, phase: W.rand(), fdt: 0, eat_t: W.uniform(0, 6), aware: 0, notice: 0, fid: 0,
              flee_hdg: 0, zig: 0, zig_t: 0, antlers: 0, jump_t: 0, lead: 0, lit: 0, reach: 0, pardoned: 0, fly_t: -1, fly_dur: 0, alt_off: 0, neck: 0, hop_t: -1, hop_from: nil, hop_hdg: 0, cls: "" };
    if (kind != "frog") {
        a.notice = W.uniform(sp.notice[0], sp.notice[1]);
        a.fid_frac = W.uniform(sp.fid[0], sp.fid[1]);
    }
    if (kind == "deer") a.antlers = W.rand() < 0.3;     # bucks in a December mix (estimate)
    append(agents, a);
    var s = W.slot_root(kind, slot);
    setprop(s ~ "/antlers", a.antlers);
    setprop(s ~ "/frame", 0);
    if (kind == "deer") set_coat(s, W.to_geo(pos)[0]);
    if (kind == "hog") {
        # feral hogs: mostly black, some brown or grizzled grey (ESTIMATE of the mix)
        var r = W.rand();
        var c = r < 0.55 ? [0.11, 0.10, 0.09] : (r < 0.85 ? [0.30, 0.20, 0.13] : [0.36, 0.34, 0.31]);
        setprop(s ~ "/coat-r", c[0]); setprop(s ~ "/coat-g", c[1]); setprop(s ~ "/coat-b", c[2]);
    }
    if (kind == "turkey") setprop(s ~ "/flying", 0);
    return a;
};
var new_group = func(kind, home, demo) {
    next_id += 1;
    var gid = kind ~ "-g" ~ next_id;
    groups[gid] = { kind: kind, home: home, demo: demo };
    return gid;
};
var place_group = func(kind, lat, lon, n, hdg, demo) {
    if (W.anchor == nil) W.aircraft_state();
    var gi = geodinfo(lat, lon);
    var ground = gi == nil ? 0 : gi[0];
    var home = W.to_local(lat, lon, ground);
    var gid = new_group(kind, home, demo);
    var placed = 0;
    for (var k = 0; k < n; k += 1) {
        var r = kind == "frog" ? 2 : 10;
        var a = add_animal(kind, gid, [home[0] + W.uniform(-r, r), home[1] + W.uniform(-r, r), ground], hdg + W.uniform(-30, 30));
        if (a != nil) { placed += 1; if (placed == 1) a.lead = 1; }     # one per herd: the red nose on December 24
    }
    if (!placed) { delete(groups, gid); return nil; }
    return gid;
};
# Public: the Wildlife window's test button (a group placed once; not part of the population).
var place_test = func(kind, lat, lon, n, hdg) { place_group(kind, lat, lon, n, hdg, 1) };

var remove_group = func(gid) {
    var keep = [];
    foreach (var a; agents) {
        if (a.gid == gid) W.free_slot(a.kind, a.slot);
        else append(keep, a);
    }
    agents = keep;
    delete(groups, gid);
    foreach (var s; keys(sites_live)) if (sites_live[s] == gid) delete(sites_live, s);
};
var remove_animal = func(a) {
    var keep = [];
    foreach (var b; agents) if (b.id != a.id) append(keep, b);
    agents = keep;
    W.free_slot(a.kind, a.slot);
    var left = 0;
    foreach (var b; agents) if (b.gid == a.gid) left += 1;
    if (!left) remove_group(a.gid);
};
var clear_all = func {
    foreach (var a; agents) W.free_slot(a.kind, a.slot);
    agents = []; groups = {}; sites_live = {};
    clear_eggs();
};
var shift = func(d) {
    forindex (var i; agents) agents[i].pos = [agents[i].pos[0] - d[0], agents[i].pos[1] - d[1], agents[i].pos[2]];
    foreach (var g; keys(groups)) groups[g].home = [groups[g].home[0] - d[0], groups[g].home[1] - d[1], groups[g].home[2]];
};
var group_dist = func(gid, ac) {
    var best = 1e9;
    foreach (var a; agents) if (a.gid == gid) {
        var dx = a.pos[0] - ac.pos[0]; var dy = a.pos[1] - ac.pos[1];
        var d = math.sqrt(dx * dx + dy * dy);
        if (d < best) best = d;
    }
    return best;
};

var populate = func(ac, e) {
    if (!W.p("enabled", 1)) return;
    var slider = W.p("ground-density", 1.0);
    var high = ac.agl > 600;
    geo_budget = 10;
    var here = W.cell_of(ac.lat, ac.lon);
    var reach = int(SP["deer"].unload / W.CELL_M) + 1;
    var wanted = {};
    var near = {};
    range_lat = ac.lat; range_lon = ac.lon;
    foreach (var kind; KINDS) setprop(ROOT ~ "/activity/" ~ kind, activity(kind, e));
    for (var di = -reach; di <= reach; di += 1)
        for (var dj = -reach; dj <= reach; dj += 1) {
            var key = (here[0] + di) ~ "," ~ (here[1] + dj);
            near[key] = 1;
            if (!contains(sites_for, key)) sites_for[key] = make_sites(here[0] + di, here[1] + dj, here[2]);
            foreach (var kind; KINDS) {
                var level = slider * activity(kind, e);
                foreach (var site; sites_for[key][kind]) {
                    var d = W.to_local(site.lat, site.lon, 0);
                    var dist = math.sqrt((d[0] - ac.pos[0]) * (d[0] - ac.pos[0]) + (d[1] - ac.pos[1]) * (d[1] - ac.pos[1]));
                    if (high or dist > SP[kind].load) continue;
                    if (!site_ready(site)) continue;
                    if (site.u < site_p(site, level)) wanted[site.id] = site;
                }
            }
        }
    foreach (var key; keys(sites_for)) if (!contains(near, key)) delete(sites_for, key);
    # Stop groups no longer wanted, but only out of plain sight (never pop out in front of you).
    foreach (var sid; keys(sites_live)) {
        var gid = sites_live[sid];
        if (!contains(groups, gid)) { delete(sites_live, sid); continue; }
        var dist = group_dist(gid, ac);
        var kind = groups[gid].kind;
        if (dist > SP[kind].unload or (!contains(wanted, sid) and dist > SP[kind].keep) or high) remove_group(gid);
    }
    foreach (var gid; keys(groups))
        if (groups[gid].demo and group_dist(gid, ac) > 2500) remove_group(gid);
    foreach (var sid; keys(wanted)) {
        if (contains(sites_live, sid)) continue;
        var site = wanted[sid];
        var sp = SP[site.kind];
        var n = sp.group[0] + int(site.size_u * (sp.group[1] - sp.group[0] + 0.999));
        if (site.kind == "frog" and site.cls == "water") continue;
        var gid = place_group(site.kind, site.lat, site.lon, n, site.u * 360, 0);
        if (gid != nil) sites_live[sid] = gid;
    }
};

# ---- behaviour ------------------------------------------------------------------------------------------
var steer = func(a, dt, sp) {
    # turn toward the wanted heading at a bounded rate; change speed at a bounded acceleration
    var dh = angdiff(a.want_hdg, a.hdg);
    var mx = sp.turn * dt * (a.speed > 6 ? 0.5 : 1);
    if (dh > mx) dh = mx; if (dh < -mx) dh = -mx;
    a.hdg = math.mod(a.hdg + dh + 360, 360);
    var dv = a.want_speed - a.speed;
    var mv = sp.accel * dt;
    if (dv > mv) dv = mv; if (dv < -mv) dv = -mv;
    a.speed += dv;
    if (a.speed < 0) a.speed = 0;
};
# ---- what a pilot can do about it: the landing light and the engine ----------------------------------------
# Landing light: lights on an approaching vehicle let animals detect it sooner and start their escape sooner,
# and they flee away from it more often instead of across its path (Canada geese and an aircraft-lit drone:
# Lunn et al. 2025, R. Soc. Open Sci. 12:250047, detection 19 m and flight-initiation 10 m farther; onboard
# lights cut the modelled collision probability 19 to 32%: Lunn, Blackwell and Fernandez-Juricic 2026,
# Ecol. Appl.). For deer, headlights alone are a weak threat cue and a light that shows the vehicle itself
# works better (review: Newman and D'Angelo 2024, Animals 14:420); a deer caught in the beam first stares
# ("deer in the headlights"), then runs as the aircraft comes on. Here, in twilight or dark (sun below 2
# degrees), an animal inside the beam (30 degrees either side of the nose, 600 m) notices you up to 1.6
# times farther off, so it runs sooner, and crosses your path half as often. The size of the effect for
# deer is an ESTIMATE from the goose and review results.
# Engine: a running engine at run-up or takeoff power is noticed by animals within their notice distance
# even with the aircraft standing still, and startles those within 60 to 150 m (more power, farther) into
# running (ESTIMATE; deer react to engine noise and run-ups are a common airport hazing practice).
var cue = { light: 0, power: 0 };
var BEAM_HALF = 30; var BEAM_M = 600; var LIGHT_GAIN = 1.6;
var light_path = func {
    if (props.globals.getNode("/controls/lighting/landing-light") != nil) return "/controls/lighting/landing-light";
    return "/controls/lighting/landing-lights";
};
var read_cues = func(e) {
    var dark = e == nil or e.sun_el < 2;
    # The light needs electrical power where the aircraft models it: its own landing-light output first,
    # then the bus volts; an aircraft that models neither (volts missing or never set) gets the switch alone.
    var powered = 1;
    var out = getprop("/systems/electrical/outputs/landing-light");
    if (out == nil) out = getprop("/systems/electrical/outputs/landing-lights");
    var volts = getprop("/systems/electrical/volts");
    if (out != nil) powered = out > 6;
    elsif (volts != nil and volts > 0) powered = volts > 6;
    cue.light = (dark and getprop(light_path()) and powered) ? 1 : 0;
    # engine power 0..1: the loudest running engine, from rpm (pistons, 2700 rpm full) or N1 (turbines)
    var p = 0;
    foreach (var en; props.globals.getNode("/engines", 1).getChildren("engine")) {
        var rpm = en.getValue("rpm"); var n1 = en.getValue("n1");
        var run = en.getValue("running");                # getValue: getBoolValue reads 0 for some of these nodes
        if (run == nil) run = (rpm or 0) > 400 or (n1 or 0) > 15;
        if (!run) continue;
        var f = n1 != nil and n1 > 0 ? (n1 - 20) / 75 : (rpm != nil ? (rpm - 700) / 2000 : 0.3);
        f = f < 0.15 ? 0.15 : (f > 1 ? 1 : f);
        if (f > p) p = f;
    }
    cue.power = p;
    setprop(ROOT ~ "/cues/landing-light", cue.light);
    setprop(ROOT ~ "/cues/engine-power", p);
};
var in_beam = func(dx, dy, ac) {
    var d = math.sqrt(dx * dx + dy * dy);
    if (d > BEAM_M) return 0;
    var brg = math.atan2(dx, dy) * R2D;
    return math.abs(angdiff(brg, ac.hdg)) < BEAM_HALF;
};

var think = func(a, ac, dt) {
    var sp = SP[a.kind];
    var g = groups[a.gid];
    var dx = a.pos[0] - ac.pos[0]; var dy = a.pos[1] - ac.pos[1];
    var d = math.sqrt(dx * dx + dy * dy);
    var acv = math.sqrt(ac.vel[0] * ac.vel[0] + ac.vel[1] * ac.vel[1]);
    var low = ac.agl < 150;
    a.t_state -= dt;
    # notice the aircraft: moving, close, or loud (run-up power); farther in the landing light's beam at night;
    # above 150 m it is only a noise in the sky
    var lit = cue.light and in_beam(dx, dy, ac);
    var reach = a.notice * (lit ? LIGHT_GAIN : 1);
    if (!a.aware and low and d < reach and (acv > 3 or d < 60 or cue.power > 0.55)) {
        a.aware = 1;
        a.lit = lit;
        a.reach = reach;                  # how far off it noticed you, so it calms only once you are farther
        if (lit) { lit_noticed += 1; setprop(ROOT ~ "/ground/noticed-in-light", lit_noticed); }
        a.fid = a.fid_frac * d;           # flight initiation distance from where it first noticed
        if (a.state != "flee") { a.state = "alert"; a.t_state = 30; }
    }
    var startle = cue.power > 0.55 and ac.agl < 30 and d < 60 + 90 * (cue.power - 0.55) / 0.45;
    if (a.aware and a.state != "flee" and (d < a.fid or d < 20 or startle)) {
        # Flee away from the aircraft's path; some bolt across it (deer do, unpredictably).
        var away = math.atan2(dx, dy) * R2D;
        if (acv > 3) {
            var trk = math.atan2(ac.vel[0], ac.vel[1]) * R2D;
            var side = angdiff(away, trk) >= 0 ? 1 : -1;
            if (W.rand() < sp.cross_chance * (a.lit ? 0.5 : 1)) side = -side;
            away = trk + side * W.uniform(55, 100);
        }
        a.flee_hdg = math.mod(away + 360, 360);
        a.state = "flee";
        if (a.kind == "turkey" and W.rand() < sp.flush) {
            a.fly_t = 0; a.fly_dur = W.uniform(10, 20);
            flushed += 1;
            setprop(ROOT ~ "/ground/flushed", flushed);
        }
        fled += 1;
        setprop(ROOT ~ "/ground/fled", fled);
        a.t_state = a.kind == "rabbit" ? W.uniform(2, 5) : W.uniform(6, 12);   # a cottontail darts to cover
    }
    if (a.state == "flee") {
        a.want_hdg = a.flee_hdg;
        if (a.kind == "rabbit") {
            # a cottontail runs in a zigzag, cutting 30 to 40 degrees each way (ESTIMATE of the pattern)
            a.zig_t -= dt;
            if (a.zig_t <= 0) { a.zig = (a.zig > 0 ? -1 : 1) * W.uniform(25, 40); a.zig_t = W.uniform(0.35, 0.8); }
            a.want_hdg = math.mod(a.flee_hdg + a.zig + 360, 360);
        }
        a.want_speed = a.fly_t >= 0 ? 13.0 : sp.run * (0.85 + 0.15 * W.rand());   # a flushed turkey flies at about 13 m/s (ESTIMATE)
        if (a.t_state <= 0 and d > a.reach) { a.state = "graze"; a.aware = 0; a.t_state = W.uniform(3, 8); }
        return;
    }
    if (a.state == "alert") {
        a.want_speed = 0;
        a.want_hdg = math.mod(math.atan2(-dx, -dy) * R2D + 360, 360);   # face the noise
        if (d > a.reach * 1.3 or a.t_state <= 0) { a.state = a.kind == "coyote" ? "roam" : "graze"; a.aware = 0; a.t_state = W.uniform(3, 8); }
        return;
    }
    # graze or roam, staying near home
    var hx = g.home[0] - a.pos[0]; var hy = g.home[1] - a.pos[1];
    var hd = math.sqrt(hx * hx + hy * hy);
    if (a.t_state <= 0) {
        if (a.kind != "coyote") {
            if (W.rand() < 0.55) { a.want_speed = 0; a.t_state = W.uniform(3, 10); }
            else { a.want_speed = W.uniform(0.4, sp.walk); a.want_hdg = math.mod(a.hdg + W.uniform(-70, 70) + 360, 360); a.t_state = W.uniform(2, 6); }
        } else {
            if (W.rand() < 0.25) { a.want_speed = 0; a.t_state = W.uniform(2, 6); }    # stops to listen, mousing
            else { a.want_speed = W.uniform(sp.walk, sp.trot); a.want_hdg = math.mod(a.hdg + W.uniform(-50, 50) + 360, 360); a.t_state = W.uniform(4, 12); }
        }
        if (hd > sp.home_r) a.want_hdg = math.mod(math.atan2(hx, hy) * R2D + W.uniform(-20, 20) + 360, 360);
    }
};
var frog_think = func(a, ac, dt) {
    a.t_state -= dt;
    var dx = a.pos[0] - ac.pos[0]; var dy = a.pos[1] - ac.pos[1];
    var d = math.sqrt(dx * dx + dy * dy);
    if (a.hop_t >= 0) return;
    var scared = d < 8 and ac.agl < 20;
    if (scared or a.t_state <= 0) {
        a.hop_t = 0;
        a.hop_from = [a.pos[0], a.pos[1]];
        var g = groups[a.gid];
        var hx = g.home[0] - a.pos[0]; var hy = g.home[1] - a.pos[1];
        a.hop_hdg = scared ? math.atan2(dx, dy) * R2D + W.uniform(-40, 40)
                  : (math.sqrt(hx * hx + hy * hy) > SP["frog"].home_r ? math.atan2(hx, hy) * R2D : W.uniform(0, 360));
        a.hdg = math.mod(a.hop_hdg + 360, 360);
        a.t_state = scared ? 0.5 : W.uniform(5, 30);
    }
};
var HOP_T = 0.35;
var HOP_M = 0.8;

# ---- ground under the animal --------------------------------------------------------------------------
var sample_ground = func(a) {
    var gp = W.to_geo([a.pos[0], a.pos[1], 0]);
    var gi = geodinfo(gp[0], gp[1]);
    if (gi == nil) return;
    a.ground = gi[0];
    var mat = (gi[1] != nil and gi[1].names != nil and size(gi[1].names)) ? gi[1].names[0] : "";
    a.cls = W.activity.habitat_class(mat);
};

# ---- moving and drawing ---------------------------------------------------------------------------------
# Leg phases for the animals drawn with jointed legs (hog, turkey): share of a stride each leg is ahead.
var LEG_OFF = {
    "walk": { fl: 0.25, fr: 0.75, hl: 0.0, hr: 0.5, l: 0.0, r: 0.5 },
    "trot": { fl: 0.0, fr: 0.5, hl: 0.5, hr: 0.0, l: 0.0, r: 0.5 },
    "gallop": { fl: 0.55, fr: 0.45, hl: 0.0, hr: 0.08, l: 0.0, r: 0.5 },
    "bound": { fl: 0.5, fr: 0.58, hl: 0.0, hr: 0.03 },          # a rabbit hops at every speed: hind feet together
};
var legs_draw = func(a, sp, node, dt) {
    var v = a.speed;
    var flying = a.fly_t >= 0;
    if (a.kind == "turkey") node.setValue("flying", flying);
    a.phase = math.mod(a.phase + dt * v / (sp.stride[0] + sp.stride[1] * v), 1);
    var gait = v < 2.2 ? "walk" : (v < 6.0 ? "trot" : "gallop");
    var gi = gait == "walk" ? 0 : (gait == "trot" ? 1 : 2);
    var still = clamp01(v / 0.3);
    var amp = sp.hip[gi] * still; var kamp = sp.knee[gi] * still;
    var off = a.kind == "rabbit" ? LEG_OFF["bound"] : LEG_OFF[gait];
    foreach (var leg; sp.legs) {
        var th = 2 * math.pi * (a.phase + off[leg]);
        var hip = flying ? -55 : amp * math.sin(th);
        var c = math.cos(th);
        node.setValue("leg-" ~ leg ~ "/hip-deg", hip);
        node.setValue("leg-" ~ leg ~ "/knee-deg", flying ? 70 : kamp * (c > 0 ? c : 0));
    }
    # head: down rooting or pecking when still, up when watching, level running or flying
    var want = a.state == "alert" ? 12 : ((a.state == "flee" or flying) ? 0 : (v < 0.3 ? (a.kind == "hog" ? -28 : (a.kind == "rabbit" ? -18 : -45)) : -6));
    var dn = want - a.neck; var mx = 90 * dt;
    a.neck += dn > mx ? mx : (dn < -mx ? -mx : dn);
    node.setValue("neck-deg", a.neck);
};

# Frames baked from Quaternius' animations (tools/quaternius_models.py); the same layout in every model.
var F_IDLE = 0; var F_EAT = 1; var F_WALK = 10; var F_GALLOP = 18; var F_JUMP = 26;
var N_WALK = 8; var N_GALLOP = 8; var N_JUMP = 6;
var EAT_T = [0.0, 0.35, 0.7, 1.2, 2.4, 3.6, 4.6, 4.85, 5.2];   # head down, crop, chew, look up: one 6 s loop
var eat_frame = func(t) {
    var k = 0;
    for (var i = 1; i < size(EAT_T); i += 1) if (t >= EAT_T[i]) k = i;
    return F_EAT + k;
};
# White-tailed deer coat: reddish-tan in summer, grey-brown in winter; they moult in spring (about April and
# May) and autumn (about September and October). Share of summer coat by month (ESTIMATE from the moult timing).
var SUMMER_SHARE = [0, 0, 0, 0.25, 0.6, 1, 1, 1, 0.6, 0.2, 0, 0];
var COAT_SUMMER = [0.58, 0.39, 0.27]; var COAT_WINTER = [0.43, 0.37, 0.31];
var set_coat = func(s, lat) {
    var mo = getprop("/sim/time/utc/month") or 1;
    if (lat < 0) mo = math.mod(mo + 5, 12) + 1;       # southern hemisphere: seasons the other way round
    var w = SUMMER_SHARE[mo - 1];
    var n = props.globals.getNode(s, 1);
    foreach (var i; [0, 1, 2]) {
        var c = COAT_WINTER[i] + (COAT_SUMMER[i] - COAT_WINTER[i]) * w;
        var ch = ["r", "g", "b"][i];
        n.setValue("coat-" ~ ch, c);
        n.setValue("coat2-" ~ ch, c * 1.15 > 1 ? 1 : c * 1.15);   # a buck's neck, a shade lighter
    }
};
var move = func(a, ac, dt) {
    var sp = SP[a.kind];
    if (a.kind == "frog") {
        if (a.hop_t >= 0) {
            a.hop_t += dt;
            var t = a.hop_t / HOP_T;
            if (t >= 1) { t = 1; a.hop_t = -1; }
            var h = a.hop_hdg * D2R;
            a.pos = [a.hop_from[0] + HOP_M * t * math.sin(h), a.hop_from[1] + HOP_M * t * math.cos(h), a.pos[2]];
            if (a.hop_t < 0) sample_ground(a);
        }
        return;
    }
    steer(a, dt, sp);
    if (a.fly_t >= 0) {
        # a flushed turkey: up to about 12 m in 2 s, then a long glide down (ESTIMATE of a short flight)
        a.fly_t += dt;
        var t = a.fly_t; var T = a.fly_dur;
        a.alt_off = t < 2 ? 12 * t / 2 : (t > T - 4 ? 12 * (T - t) / 4 : 12);
        if (t >= T) { a.fly_t = -1; a.alt_off = 0; a.speed = a.speed > sp.run ? sp.run : a.speed; }
    }
    if (a.speed > 0.01) {
        var h = a.hdg * D2R;
        var nx = a.pos[0] + a.speed * dt * math.sin(h);
        var ny = a.pos[1] + a.speed * dt * math.cos(h);
        var s = a.fly_t >= 0 ? nil : fence_block(a, nx, ny);
        if (s != nil) {
            # Stopped by the fence: turn along it, the way that is nearest the heading it had.
            var fh = math.atan2(s[2] - s[0], s[3] - s[1]) * R2D;
            if (math.abs(angdiff(fh, a.hdg)) > 90) fh += 180;
            a.hdg = math.mod(fh + 360, 360); a.want_hdg = a.hdg;
            if (a.state == "flee") a.flee_hdg = a.hdg;
            a.speed *= 0.5;
        } else {
            a.pos = [nx, ny, a.pos[2]];
        }
    }
    a.t_ground -= dt;
    if (a.t_ground <= 0) {
        var was = a.cls;
        sample_ground(a);
        a.t_ground = a.speed > 4 ? 0.25 : (a.speed > 0.3 ? 0.6 : 2.0);
        if (a.cls == "water") {
            # deer and coyotes don't wade into a lake here: step back and turn
            var h = a.hdg * D2R;
            a.pos = [a.pos[0] - 2 * math.sin(h), a.pos[1] - 2 * math.cos(h), a.pos[2]];
            a.hdg = math.mod(a.hdg + 180 + W.uniform(-40, 40), 360); a.want_hdg = a.hdg;
            if (a.state == "flee") a.flee_hdg = a.hdg;
            sample_ground(a);
        }
    }
};
var smooth = func(cur, want, rate, dt) {
    var d = want - cur; var m = rate * dt;
    return cur + (d > m ? m : (d < -m ? -m : d));
};
var draw = func(a, dt, d_ac) {
    var sp = SP[a.kind];
    var s = W.slot_root(a.kind, a.slot);
    var node = props.globals.getNode(s);
    var bob = 0; var pitch = 0;
    var detail = d_ac < 300 or math.mod(frame_n, 5) == 0;
    if (a.kind == "deer") node.setValue("red-nose", a.lead and xmas_eve);
    elsif (a.kind == "turkey") node.setValue("hat", thanksgiving);
    if (a.kind == "frog") {
        var hip = 0; var knee = 0;
        if (a.hop_t >= 0) {
            var t = a.hop_t / HOP_T;
            var sn = math.sin(math.pi * t);
            hip = -70 * sn; knee = -60 * sn; bob = 0.15 * sn; pitch = 20 * math.cos(math.pi * t);
        }
        node.setValues({ "leg-hl/hip-deg": hip, "leg-hr/hip-deg": hip, "leg-hl/knee-deg": knee, "leg-hr/knee-deg": knee });
    } elsif (contains(sp, "legs")) {
        if (detail) legs_draw(a, sp, node, dt);
        bob += a.alt_off;
        if (a.kind == "rabbit" and a.speed > 0.15) {
            # each bound lifts it: a few cm at a slow hop, about 0.2 m at a run (ESTIMATE)
            var sn = math.sin(math.pi * a.phase);
            bob += (0.04 + 0.02 * a.speed) * sn;
            pitch = 8 * math.cos(math.pi * a.phase);
        }
    } else {
        a.fdt += dt;
        if (detail) {
            var fdt = a.fdt; a.fdt = 0;
            var v = a.speed; var fr = F_IDLE;
            if (a.jump_t > 0) {
                fr = F_JUMP + int(clamp01(1 - a.jump_t / 0.7) * (N_JUMP - 0.001));
            } elsif (v > sp.gallop_v) {
                # the stride rate changes little with speed; the stride length does the rest
                a.phase = math.mod(a.phase + fdt * (1.3 + 0.065 * v), 1);
                fr = F_GALLOP + int(a.phase * N_GALLOP);
            } elsif (v > 0.15) {
                var f = v / sp.walk_stride;
                a.phase = math.mod(a.phase + fdt * (f < 0.35 ? 0.35 : (f > 1.6 ? 1.6 : f)), 1);
                fr = F_WALK + int(a.phase * N_WALK);
            } elsif (a.state == "graze") {
                a.eat_t = math.mod(a.eat_t + fdt, 6.0);
                fr = eat_frame(a.eat_t);
            }
            node.setValue("frame", fr);
        }
    }
    if (a.jump_t > 0) {
        # clearing a low fence: the jump pose lifts the hooves about 0.55 m; this adds the rest (about 1.25 m in all)
        var t = 1 - a.jump_t / 0.7;
        bob += 0.7 * math.sin(math.pi * t);
        a.jump_t -= dt;
    }
    var g = W.to_geo([a.pos[0], a.pos[1], a.ground + bob]);
    node.setValues({ "latitude-deg": g[0], "longitude-deg": g[1], "elevation-ft": g[2] / W.FT,
                     "heading-deg": a.hdg, "pitch-deg": pitch, "roll-deg": 0, "visible": 1,
                     "id": a.id, "t": t_now, "speed-mps": a.speed });
};

# ---- contacts with the aircraft ---------------------------------------------------------------------------
var strike_n = nil;
var check_strike = func(a, ac, ac_prev) {
    if (ac.agl > 8 + a.alt_off or a.kind == "frog") return 0;
    var vx = ac.vel[0]; var vy = ac.vel[1];
    var v = math.sqrt(vx * vx + vy * vy);
    if (v < 3) return 0;
    # closest point on the aircraft's path this frame
    var px = ac_prev[0]; var py = ac_prev[1];
    var qx = ac.pos[0] - px; var qy = ac.pos[1] - py;
    var L2 = qx * qx + qy * qy;
    var t = L2 > 1e-6 ? ((a.pos[0] - px) * qx + (a.pos[1] - py) * qy) / L2 : 1;
    t = t < 0 ? 0 : (t > 1 ? 1 : t);
    var cx = px + t * qx; var cy = py + t * qy;
    var rx = a.pos[0] - cx; var ry = a.pos[1] - cy;
    var h = ac.hdg * D2R;
    var fwd = rx * math.sin(h) + ry * math.cos(h);
    var right = rx * math.cos(h) - ry * math.sin(h);
    var half = W.ac_radius();
    if (math.abs(right) > half or math.abs(fwd) > 4) return 0;
    # Height: the aircraft's lowest parts (gear, propeller tip, wing) are about 1 m below its reference
    # point on a light single; the animal reaches its shoulder height.
    var low_pt = ac.agl - 1.0;
    if (a.alt_off > ac.agl + 1.5) return 0;            # a flying turkey passing over the aircraft
    if (low_pt > SP[a.kind].height + a.alt_off) return 0;
    if (a.kind == "turkey" and thanksgiving) {
        # pardoned for the day: no strike, and a tip once for each turkey
        if (!a.pardoned) {
            a.pardoned = 1;
            logprint(LOG_INFO, "mga-wildlife: wild turkey pardoned (Thanksgiving), no strike");
            if (W.p("announce-strikes", 1)) gui.popupTip("A wild turkey crossed your path: pardoned, it's Thanksgiving", 4);
        }
        return 0;
    }
    var loc = math.abs(right) < 1.2 ? (ac.agl < 2.5 ? "propeller and nose gear" : "nose")
            : (right > 0 ? "right wing" : "left wing");
    if (math.abs(right) < 2.0 and math.abs(right) >= 1.2 and ac.agl < 2.5) loc = right > 0 ? "right main gear" : "left main gear";
    var vrel = v + a.speed * 0.3;
    var n = (strike_n.getValue("count") or 0) + 1;
    strike_n.setValues({
        "count": n,
        "last/species": SP[a.kind].latin,
        "last/common-name": SP[a.kind].name,
        "last/mass-kg": SP[a.kind].mass,
        "last/relative-speed-mps": vrel,
        "last/kinetic-energy-j": 0.5 * SP[a.kind].mass * vrel * vrel,
        "last/location": loc,
        "last/time-sec": getprop("/sim/time/elapsed-sec"),
        "last/agl-m": ac.agl,
        "last/ias-kt": getprop("/velocities/airspeed-kt") or 0,
        "last/ground": a.alt_off < 0.5 ? 1 : 0,
    });
    strike_n.getNode("signal", 1).setIntValue(n);
    logprint(LOG_INFO, sprintf("mga-wildlife: ground strike, %s, %s, %.0f m/s", SP[a.kind].name, loc, vrel));
    if (W.p("announce-strikes", 1)) gui.popupTip(sprintf("Wildlife strike: %s (%s)", SP[a.kind].name, loc), 4);
    return 1;
};

# ---- Easter Sunday: giant eggs beside the runway ------------------------------------------------------------
# Six painted eggs, 0.9 m tall, in the grass 30 to 45 m out from the edge of the runway nearest you, with a
# cottontail by each where cottontails live. The user's holiday joke; not wildlife, nothing strikes them.
var EGG_N = 6;
var EGG_COLOURS = [[[0.93, 0.52, 0.70], [0.99, 0.90, 0.42]], [[0.45, 0.66, 0.95], [0.97, 0.97, 0.95]],
                   [[0.55, 0.85, 0.50], [0.72, 0.52, 0.90]], [[0.98, 0.66, 0.30], [0.40, 0.62, 0.95]],
                   [[0.75, 0.55, 0.92], [0.98, 0.86, 0.36]], [[0.98, 0.95, 0.55], [0.90, 0.40, 0.55]]];
var eggs = [];             # { slot, lat, lon }
var eggs_where = "";       # airport and runway the eggs are beside
var nearest_runway = func(lat, lon) {
    var apt = airportinfo();
    if (apt == nil) return nil;
    var here = geo.Coord.new().set_latlon(lat, lon);
    var best = nil;
    foreach (var rid; keys(apt.runways)) {
        var r = apt.runways[rid];
        var thr = geo.Coord.new().set_latlon(r.lat, r.lon);
        var d = thr.distance_to(here);
        var rel = (thr.course_to(here) - r.heading) * D2R;
        var x = d * math.cos(rel); var y = math.abs(d * math.sin(rel));
        var off = (x < 0 ? -x : (x > r.length ? x - r.length : 0)) + y;
        if (best == nil or off < best.off) best = { apt: apt.id, id: rid, r: r, thr: thr, off: off };
    }
    return best;
};
var clear_eggs = func {
    foreach (var e; eggs) W.free_slot("egg", e.slot);
    eggs = []; eggs_where = "";
    setprop(ROOT ~ "/holiday/eggs", 0);
};
var place_eggs = func(ac) {
    var b = nearest_runway(ac.lat, ac.lon);
    if (b == nil or b.off > 3000) return 0;
    var r = b.r;
    for (var k = 0; k < EGG_N; k += 1) {
        var slot = W.take_slot("egg");
        if (slot == nil) break;
        var x = r.length * (0.12 + 0.76 * (k + W.uniform(0.2, 0.8)) / EGG_N);
        var side = math.mod(k, 2) ? 1 : -1;
        var y = side * (r.width / 2 + W.uniform(30, 45));
        var c = geo.Coord.new(b.thr);
        c.apply_course_distance(r.heading, x);
        c.apply_course_distance(r.heading + 90, y);
        var gi = geodinfo(c.lat(), c.lon());
        var elev = gi == nil ? ac.pos[2] - ac.agl : gi[0];
        var col = EGG_COLOURS[math.mod(k, size(EGG_COLOURS))];
        var s = W.slot_root("egg", slot);
        props.globals.getNode(s, 1).setValues({
            "latitude-deg": c.lat(), "longitude-deg": c.lon(), "elevation-ft": elev / W.FT,
            "heading-deg": W.uniform(0, 360), "pitch-deg": W.uniform(-6, 6), "roll-deg": W.uniform(-6, 6),
            "coat-r": col[0][0], "coat-g": col[0][1], "coat-b": col[0][2],
            "coat2-r": col[1][0], "coat2-g": col[1][1], "coat2-b": col[1][2], "visible": 1 });
        append(eggs, { slot: slot, lat: c.lat(), lon: c.lon() });
        logprint(LOG_INFO, sprintf("mga-wildlife: Easter egg %d at %.6f %.6f (%.0f m along, %.0f m out)", k, c.lat(), c.lon(), x, y));
        if (in_range("rabbit", c.lat(), c.lon())) {
            var h = geo.Coord.new(c); h.apply_course_distance(W.uniform(0, 360), 1.5);
            place_group("rabbit", h.lat(), h.lon(), 1, W.uniform(0, 360), 1);
        }
    }
    eggs_where = b.apt ~ " runway " ~ b.id;
    setprop(ROOT ~ "/holiday/eggs", size(eggs));
    logprint(LOG_INFO, sprintf("mga-wildlife: %d Easter eggs beside %s", size(eggs), eggs_where));
    return size(eggs);
};
var eggs_check = func(ac) {
    if (!easter_day) { if (size(eggs)) clear_eggs(); return; }
    if (size(eggs)) {
        # moved on to another airport: take them up and lay them again there
        var e0 = geo.Coord.new().set_latlon(eggs[0].lat, eggs[0].lon);
        if (e0.distance_to(geo.Coord.new().set_latlon(ac.lat, ac.lon)) > 6000) clear_eggs();
        return;
    }
    if (ac.agl < 300) place_eggs(ac);
};

# ---- per frame ---------------------------------------------------------------------------------------------
var ac_prev = nil;
var test_deer_gid = nil;
var update = func(ac, e, dt) {
    if (W == nil) return;
    t_now += dt;
    frame_n += 1;
    if (strike_n == nil) strike_n = props.globals.getNode(ROOT ~ "/strike", 1);
    if (size(fences) and fence_anchor != W.anchor) index_fences();
    if (fence_models_left and math.mod(frame_n, 30) == 1) fence_models_left = place_fence_models();
    t_pop -= dt;
    if (t_pop <= 0 and e != nil) { check_holidays(); eggs_check(ac); populate(ac, e); t_pop = 1.0; publish(ac); }
    if (math.mod(frame_n, 10) == 1) read_cues(e);
    if (ac_prev == nil) ac_prev = [ac.pos[0], ac.pos[1]];
    var gone = [];
    foreach (var a; agents) {
        var dx = a.pos[0] - ac.pos[0]; var dy = a.pos[1] - ac.pos[1];
        var d = math.sqrt(dx * dx + dy * dy);
        if (a.kind == "frog") frog_think(a, ac, dt); else think(a, ac, dt);
        move(a, ac, dt);
        if (check_strike(a, ac, ac_prev)) { append(gone, a); continue; }
        draw(a, dt, d);
    }
    foreach (var a; gone) remove_animal(a);
    ac_prev = [ac.pos[0], ac.pos[1]];
};
var publish = func(ac) {
    var n = {};
    foreach (var k; KINDS) n[k] = 0;
    var best = nil; var bd = 1e9;
    foreach (var a; agents) {
        n[a.kind] += 1;
        if (a.kind == "frog") continue;
        var dx = a.pos[0] - ac.pos[0]; var dy = a.pos[1] - ac.pos[1];
        var d = math.sqrt(dx * dx + dy * dy);
        if (d < bd) { bd = d; best = a; }
    }
    foreach (var k; KINDS) setprop(ROOT ~ "/count/" ~ k, n[k]);
    setprop(ROOT ~ "/fences/text", fence_note);
    if (best == nil) { setprop(ROOT ~ "/nearest-ground/text", "none out near you"); return; }
    var brg = angdiff(math.atan2(best.pos[0] - ac.pos[0], best.pos[1] - ac.pos[1]) * R2D, ac.hdg);
    var side = math.abs(brg) < 15 ? "ahead" : (math.abs(brg) > 165 ? "behind"
        : sprintf("%d deg %s", math.abs(brg), brg > 0 ? "right" : "left"));
    setprop(ROOT ~ "/nearest-ground/text", sprintf("%s, %d m, %s, %s", SP[best.kind].name, bd, side,
        best.state == "flee" ? "running" : (best.state == "alert" ? "watching you" : (best.speed > 0.3 ? "moving" : "standing"))));
};

var init = func(w) {
    W = w;
    load_fences();
};
