# mga-wildlife sea life: dolphins and whales where they really are, off the Georgia coast and around the
# carrier starts (fgfs-mga, GPL-2.0-or-later), 2026-12-24. Loaded into namespace mgaWildlife_marine after
# wildlife.nas; wildlife.nas calls update() every frame and shift() when its local frame re-centres.
#
# Only where measured numbers exist; each zone names its source, and what is worked out from it is marked:
#  - Tamanend's bottlenose dolphins (Tursiops erebennus), South Carolina/Georgia Coastal Stock: 9,121
#    (CV 0.28) from the shore to about the 200 m line, Little River Inlet SC (33.8 N) to the Georgia/Florida
#    line (30.7 N), most of them in water under 20 m deep (NOAA Fisheries stock assessment 2024, summer 2021
#    aerial survey, Garrison and Dias 2024). Spread here over the sea within about 30 km of shore (roughly
#    15,000 km2, an ESTIMATE of the 0-20 m band): 0.6 per km2.
#  - The Southern Georgia Estuarine System Stock (St Simons, Jekyll and St Andrew Sounds, the Brunswick and
#    Turtle Rivers, out to 1 km off the beach): 194 counted in its northern part, St Simons Sound to Altamaha
#    Sound, winters 2008-2009 (NOAA stock assessment 2014, Balmer et al. 2013), less than half its range. The
#    report gives no water area, so the 1 per km2 of estuary used here is an ESTIMATE.
#  - North Atlantic right whales (Eubalaena glacialis), about 380 in all (NOAA). They calve off Georgia and
#    north-east Florida from November 15 to April 15 (the season of NOAA's southeast seasonal management
#    area); the 2025-2026 season saw 129 different whales there: 23 mothers with 23 new calves, 20 other
#    adult females, 39 adult males and 24 juveniles (NOAA Fisheries). How many are there at one time, and
#    over how much sea, is an ESTIMATE: about 40 at the peak over roughly 30,000 km2 (0.0013 per km2), so
#    one is a rare sight, as for real. Federal law bars approaching within 500 yards (460 m) by aircraft
#    (50 CFR 224.103(c)); a tip says so when you are that close.
#  - Common bottlenose dolphins of the western North Atlantic offshore stock (Tursiops truncatus): 64,587
#    (CV 0.24) on the outer shelf and slope from Georges Bank to Florida (NOAA stock assessment 2023), here
#    for the Virginia Capes and Western Atlantic carrier starts. Over roughly 400,000 km2 (ESTIMATE): 0.15
#    per km2, at sea at least 40 km from land.
#  - Humpback whales (Megaptera novaeangliae) around the main Hawaiian Islands in winter: a peak of 11,278
#    (CV 0.56) in the Hawaiian EEZ in 2020 (NOAA stock assessment 2022, Becker et al. 2022), there from
#    about December to April, most in February and March. Most stay over shallow water near the islands;
#    0.3 per km2 within 10 km of land at the peak is an ESTIMATE, and the month shares are too. Aircraft
#    may not come within 1,000 ft (305 m) of a humpback there (50 CFR 216.19); a tip says so.
# Not drawn: sharks, fish and manta rays (seldom seen from an aircraft, and no counts to place them by).
#
# What you see from the air is an animal coming up to breathe. Dolphins roll up a few times in a row
# (about 1.3 s each) and stay down 15 to 40 s between; whales show their backs and blow 3 to 6 times about
# 20 to 40 s apart, then dive for 5 to 15 minutes (calves come up more often), raising the tail on the last
# breath. Those timings are ESTIMATES of the usual patterns. Whales and dolphins react most to aircraft
# passing low: in Patenaude et al. 2002 (Mar. Mamm. Sci. 18:309) most reactions of bowhead whales and
# belugas came with fixed-wing aircraft at or below 182 m and within 250 m to the side, about 3 in 4 of
# those passes; here an animal that is up then dives early. Nothing here strikes the aircraft.

var W = nil;
var ROOT = "/sim/mga-wildlife";
var D2R = math.pi / 180; var R2D = 180 / math.pi;
var KINDS = ["dolphin", "whale"];
var SEA = ["Ocean", "Lagoon"];
var ESTUARY = ["Estuary", "Watercourse", "Lagoon"];
var WATERS = ["Ocean", "Estuary", "Watercourse", "Lagoon", "Lake", "Reservoir", "IntermittentLake", "IntermittentReservoir"];
var ALL_YEAR = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1];
var ZONES = [
    { id: "sc-ga-coastal", kind: "dolphin", name: "Tamanend's bottlenose dolphin", latin: "Tursiops erebennus",
      box: [30.7, 33.8, -81.8, -78.4], mats: SEA, near: [30, [270]], density: 0.6, group: [2, 10], month: ALL_YEAR },
    { id: "southern-georgia-estuary", kind: "dolphin", name: "Tamanend's bottlenose dolphin", latin: "Tursiops erebennus",
      box: [30.7, 31.4, -81.8, -81.2], mats: ESTUARY, near: nil, density: 1.0, group: [2, 6], month: ALL_YEAR },
    { id: "right-whale-calving", kind: "whale", sp: "rwhale", name: "North Atlantic right whale", latin: "Eubalaena glacialis",
      box: [29.0, 32.0, -81.6, -79.8], mats: SEA, near: [50, [270]], density: 0.0013, group: [1, 2], calf: 0.36,
      length: 15.0, calf_length: 4.5, coat: [0.06, 0.06, 0.07], coat2: [0.10, 0.10, 0.11], blow_m: 5.0, rule_m: 460,
      rule: "You are within 500 yards of a North Atlantic right whale: federal law bars aircraft from coming closer (50 CFR 224.103)",
      season: [11, 15, 4, 15], month: [1.0, 1.0, 0.6, 0.3, 0, 0, 0, 0, 0, 0, 0.3, 0.7] },
    { id: "wna-offshore", kind: "dolphin", name: "common bottlenose dolphin (offshore)", latin: "Tursiops truncatus",
      box: [33.0, 41.0, -76.0, -68.0], mats: SEA, far: [40, [270]], density: 0.15, group: [5, 25], month: ALL_YEAR },
    { id: "hawaii-humpback", kind: "whale", sp: "humpback", name: "humpback whale", latin: "Megaptera novaeangliae",
      box: [18.8, 22.4, -160.6, -154.6], mats: SEA, near: [10, [0, 90, 180, 270]], density: 0.3, group: [1, 3], calf: 0.25,
      length: 14.0, calf_length: 4.5, coat: [0.09, 0.09, 0.10], coat2: [0.82, 0.82, 0.80], blow_m: 3.0, rule_m: 305,
      rule: "You are within 1,000 ft of a humpback whale: in Hawaii aircraft may not come closer (50 CFR 216.19)",
      month: [0.7, 1.0, 1.0, 0.4, 0.05, 0, 0, 0, 0, 0, 0.05, 0.3] },
];
var SP = {
    "dolphin": { load: 1800, unload: 2300, speed: 1.6, half: 0.25, show: 0.12, offset: [3, 12] },
    "whale": { load: 6000, unload: 7500, speed: 1.0, half: 1.65, show: 0.35, offset: [12, 40] },
};
var MODEL_LEN = 10.0;            # tools/sea_models.py draws the whale 10 m long; `scale` sizes it

var agents = [];
var groups = {};
var next_id = 0;
var t_pop = 0;
var geo_budget = 0;
var tries = {};                  # zone id -> [tried, accepted]: the share of the disc that is the zone's water
var near_cache = {};
var surfacings = 0;
var dived_early = 0;
var too_close = 0;

var clamp01 = func(x) { x < 0 ? 0 : (x > 1 ? 1 : x) };
var has = func(list, s) { foreach (var x; list) if (x == s) return 1; return 0; };
var in_box = func(b, lat, lon) { lat >= b[0] and lat <= b[1] and lon >= b[2] and lon <= b[3] };
var local_month_day = func {
    var m = getprop("/sim/time/utc/month") or 1; var d = getprop("/sim/time/utc/day") or 1;
    return [m, d];
};
var in_season = func(z) {
    if (!contains(z, "season")) return 1;
    var md = local_month_day(); var s = z.season;
    var v = md[0] * 100 + md[1]; var a = s[0] * 100 + s[1]; var b = s[2] * 100 + s[3];
    return a > b ? (v >= a or v <= b) : (v >= a and v <= b);
};
var zone_level = func(z) {
    if (!in_season(z)) return 0;
    var m = getprop("/sim/time/utc/month") or 1;
    return z.month[m - 1];
};

# ---- where: the zone's water, near enough to land or far enough out ---------------------------------------
var mat_at = func(lat, lon) {
    var gi = geodinfo(lat, lon);
    if (gi == nil) return nil;
    var m = (gi[1] != nil and gi[1].names != nil and size(gi[1].names)) ? gi[1].names[0] : "";
    return [m, gi[0]];
};
# land within km in any of the given directions (looked at a third, two thirds and the whole way)
var land_within = func(lat, lon, km, dirs) {
    var key = sprintf("%.2f,%.2f,%d", lat, lon, km);
    if (contains(near_cache, key)) return near_cache[key];
    var c = geo.Coord.new().set_latlon(lat, lon);
    var found = 0;
    foreach (var d; dirs) {
        foreach (var f; [0.33, 0.66, 1.0]) {
            var p = geo.Coord.new(c).apply_course_distance(d, km * 1000 * f);
            geo_budget -= 1;
            var m = mat_at(p.lat(), p.lon());
            if (m == nil) return nil;                          # scenery not there yet: decide later
            if (!has(WATERS, m[0])) { found = 1; break; }
        }
        if (found) break;
    }
    near_cache[key] = found;
    return found;
};
var qualifies = func(z, lat, lon) {
    if (!in_box(z.box, lat, lon)) return nil;
    geo_budget -= 1;
    var m = mat_at(lat, lon);
    if (m == nil or !has(z.mats, m[0])) return nil;
    if (z.near != nil and land_within(lat, lon, z.near[0], z.near[1]) != 1) return nil;
    if (contains(z, "far") and land_within(lat, lon, z.far[0], z.far[1]) != 0) return nil;
    return m;
};

# ---- groups and animals -----------------------------------------------------------------------------------
var new_group = func(z, lat, lon, water_h, demo) {
    var sp = SP[z.kind];
    next_id += 1;
    var gid = z.kind ~ "-sea" ~ next_id;
    var c = W.to_local(lat, lon, 0);
    var g = { zone: z, c: [c[0], c[1]], hdg: W.uniform(0, 360), want: 0, water: water_h, demo: demo,
              t_turn: W.uniform(10, 40), t_check: W.uniform(5, 10), members: 0 };
    g.want = g.hdg;
    var n = z.group[0] + int(W.rand() * (z.group[1] - z.group[0] + 0.999));
    var with_calf = z.kind == "whale" and contains(z, "calf") and W.rand() < z.calf;
    if (with_calf) n = 2;
    for (var k = 0; k < n; k += 1) {
        var slot = W.take_slot(z.kind);
        if (slot == nil) break;
        next_id += 1;
        var calf = with_calf and k == 1;
        var r = calf ? 5 : (k == 0 ? 0 : W.uniform(sp.offset[0], sp.offset[1]));
        var b = W.uniform(0, 2 * math.pi);
        var a = { id: z.kind ~ "-" ~ next_id, kind: z.kind, slot: slot, gid: gid, off: [r * math.sin(b), r * math.cos(b)],
                  calf: calf, len: 0, state: "down", t: W.uniform(2, z.kind == "whale" ? 120 : 20), n: 0, rt: 0,
                  z: -4, pitch: 0, blow_t: 0, told: 0, react: 0, x: nil, y: nil };
        if (z.kind == "whale") {
            a.len = calf ? z.calf_length : z.length * W.uniform(0.9, 1.05);
            var s = W.slot_root("whale", slot);
            var col = props.globals.getNode(s, 1);
            col.setValues({ "coat-r": z.coat[0], "coat-g": z.coat[1], "coat-b": z.coat[2],
                            "coat2-r": z.coat2[0], "coat2-g": z.coat2[1], "coat2-b": z.coat2[2],
                            "scale": a.len / MODEL_LEN, "blow": 0 });
        }
        append(agents, a);
        g.members += 1;
    }
    if (!g.members) return nil;
    groups[gid] = g;
    return gid;
};
var remove_group = func(gid) {
    var keep = [];
    foreach (var a; agents) { if (a.gid == gid) W.free_slot(a.kind, a.slot); else append(keep, a); }
    agents = keep;
    delete(groups, gid);
};
var clear_all = func {
    foreach (var a; agents) W.free_slot(a.kind, a.slot);
    agents = []; groups = {};
};
var shift = func(d) {
    foreach (var gid; keys(groups)) groups[gid].c = [groups[gid].c[0] - d[0], groups[gid].c[1] - d[1]];
};
# Public: a test group placed once (the probe and the Wildlife window), not part of the population.
var place_test = func(zone_id, lat, lon) {
    if (W.anchor == nil) W.aircraft_state();
    foreach (var z; ZONES) if (z.id == zone_id) return new_group(z, lat, lon, 0, 1);
    return nil;
};

# Public: the Wildlife window's Test sea life button. A test group 800 m ahead on open water: the whale of the
# zone you are in (a humpback in Hawaii, otherwise a right whale) and a group of dolphins 300 m to its left.
var test_ahead = func(c = nil, hd = nil) {
    if (W.anchor == nil) W.aircraft_state();
    if (c == nil) c = geo.aircraft_position();
    if (hd == nil) hd = getprop("/orientation/heading-deg") or 0;
    var w = geo.Coord.new(c).apply_course_distance(hd, 800);
    var m = mat_at(w.lat(), w.lon());
    if (m == nil or !has(WATERS, m[0])) { gui.popupTip("Test sea life: no open water 800 m ahead", 4); return 0; }
    var wz = in_box([18.8, 22.4, -160.6, -154.6], c.lat(), c.lon()) ? "hawaii-humpback" : "right-whale-calving";
    var d = geo.Coord.new(w).apply_course_distance(hd - 90, 300);
    var ids = [];
    foreach (var z; ZONES) if (z.id == wz or z.id == "wna-offshore") {
        var p = z.id == wz ? w : d;
        var gid = new_group(z, p.lat(), p.lon(), m[1], 1);
        if (gid != nil) append(ids, gid);
    }
    foreach (var a; agents) foreach (var gid; ids) if (a.gid == gid) { a.t = 1; if (a.kind == "whale") a.n = 6; }
    gui.popupTip("Test sea life: a whale 800 m ahead and dolphins to its left (not part of the real population)", 4);
    return size(ids);
};

var populate = func(ac) {
    var lat = ac.lat; var lon = ac.lon;
    geo_budget = 8;
    foreach (var gid; keys(groups)) {
        var g = groups[gid];
        var dx = g.c[0] - ac.pos[0]; var dy = g.c[1] - ac.pos[1];
        var far = SP[g.zone.kind].unload * (g.demo ? 2 : 1);
        if (dx * dx + dy * dy > far * far) remove_group(gid);
    }
    var dens = W.p("sea-density", 1.0);
    foreach (var z; ZONES) {
        var sp = SP[z.kind];
        var pad = sp.load / 111000;
        if (lat < z.box[0] - pad or lat > z.box[1] + pad or lon < z.box[2] - pad / math.cos(lat * D2R) or lon > z.box[3] + pad / math.cos(lat * D2R)) continue;
        var level = zone_level(z) * dens;
        if (level <= 0) continue;
        if (!contains(tries, z.id)) tries[z.id] = [0, 0];
        var tr = tries[z.id];
        var have = 0;
        foreach (var gid; keys(groups)) if (groups[gid].zone.id == z.id and !groups[gid].demo) have += groups[gid].members;
        var mean = (z.group[0] + z.group[1]) / 2;
        var k = 0;
        while (k < 2 and geo_budget > 0) {
            k += 1;
            var r = sp.load * math.sqrt(W.rand()); var b = W.uniform(0, 2 * math.pi);
            var p = geo.Coord.new().set_latlon(lat, lon).apply_course_distance(b * R2D, r);
            var m = qualifies(z, p.lat(), p.lon());
            tr[0] += 1;
            if (m == nil) continue;
            tr[1] += 1;
            var want = z.density * level * math.pi * sp.load * sp.load / 1e6 * tr[1] / tr[0];
            if (have + mean / 2 < want) {
                var gid = new_group(z, p.lat(), p.lon(), m[1], 0);
                if (gid != nil) have += groups[gid].members;
            }
        }
    }
};

# ---- swimming and breathing -------------------------------------------------------------------------------
var step_group = func(g, dt) {
    var sp = SP[g.zone.kind];
    g.t_turn -= dt;
    if (g.t_turn <= 0) { g.want = math.mod(g.hdg + W.uniform(-40, 40) + 360, 360); g.t_turn = W.uniform(15, 60); }
    var dh = math.mod(g.want - g.hdg + 540, 360) - 180;
    var mx = 6 * dt;
    g.hdg = math.mod(g.hdg + (dh > mx ? mx : (dh < -mx ? -mx : dh)) + 360, 360);
    var h = g.hdg * D2R;
    var nx = g.c[0] + sp.speed * dt * math.sin(h); var ny = g.c[1] + sp.speed * dt * math.cos(h);
    g.t_check -= dt;
    if (g.t_check <= 0 and !g.demo) {
        g.t_check = 10;
        # keep to the zone's water: look 150 m ahead, turn back if it isn't
        var ah = W.to_geo([g.c[0] + 150 * math.sin(h), g.c[1] + 150 * math.cos(h), 0]);
        var m = mat_at(ah[0], ah[1]);
        if (m != nil and !has(g.zone.mats, m[0])) { g.want = math.mod(g.hdg + 180 + W.uniform(-30, 30), 360); g.t_turn = 40; }
    }
    g.c = [nx, ny];
};
# One animal's breathing cycle. z: its middle's height against the water (m); pitch: nose up +.
var breathe = func(a, g, ac, d, dt) {
    var z = g.zone; var whale = a.kind == "whale";
    var sc = whale ? a.len / MODEL_LEN : 1;
    var half = SP[a.kind].half * sc; var show = SP[a.kind].show * sc;
    var up_z = -half + show; var low_z = -half - (whale ? 2.5 : 1.0); var deep_z = -half - 6;
    # low and close: an animal that is up dives early (Patenaude et al. 2002: <= 182 m up, <= 250 m aside)
    if (a.state != "down" and ac.agl < 182 and d < 250 and !a.react) {
        a.react = 1;
        if (W.rand() < 0.73) { a.n = 0; a.state = "dive"; a.t = whale ? 4 : 1.2; dived_early += 1; setprop(ROOT ~ "/marine/dived-early", dived_early); }
    }
    if (ac.agl > 400 or d > 600) a.react = 0;
    a.t -= dt;
    if (a.state == "down") {
        a.z = deep_z; a.pitch = 0;
        if (a.t <= 0) {
            a.state = "rise"; a.n = whale ? 3 + int(W.rand() * 4) : 2 + int(W.rand() * 3);
            a.t = whale ? 2.0 : 0.65; surfacings += 1; setprop(ROOT ~ "/marine/surfacings", surfacings);
        }
    } elsif (!whale) {
        # dolphin: each roll an arc, nose up then over (1.3 s), a few seconds between
        if (a.state == "rise") {
            var t = 1 - a.t / 0.65;
            a.z = low_z + (up_z - low_z) * math.sin(math.pi / 2 * clamp01(t)); a.pitch = 25 * (1 - clamp01(t));
            if (a.t <= 0) { a.state = "over"; a.t = 0.65; }
        } elsif (a.state == "over") {
            var t = 1 - a.t / 0.65;
            a.z = up_z + (low_z - up_z) * math.sin(math.pi / 2 * clamp01(t)); a.pitch = -25 * clamp01(t);
            if (a.t <= 0) { a.n -= 1; if (a.n > 0) { a.state = "gap"; a.t = W.uniform(2, 4); } else { a.state = "dive"; a.t = 1.2; } }
        } elsif (a.state == "gap") {
            a.z = low_z; a.pitch = 0;
            if (a.t <= 0) { a.state = "rise"; a.t = 0.65; }
        } else {
            a.z = low_z + (deep_z - low_z) * clamp01(1 - a.t / 1.2); a.pitch = -15;
            if (a.t <= 0) { a.state = "down"; a.t = W.uniform(15, 40); }
        }
    } else {
        # whale: rise (2 s), blow and back at the surface (4 s), sink a little (3 s), stay shallow 20 to 40 s;
        # after the last breath, a 4 s dive with the tail raised
        if (a.state == "rise") {
            var t = clamp01(1 - a.t / 2.0);
            a.z = low_z + (up_z - low_z) * t; a.pitch = 4 * (1 - t);
            if (a.t <= 0) { a.state = "up"; a.t = 4.0; a.blow_t = 2.5; }
        } elsif (a.state == "up") {
            a.z = up_z; a.pitch = 0;
            if (a.t <= 0) {
                a.n -= 1;
                if (a.n > 0) { a.state = "sink"; a.t = 3.0; } else { a.state = "dive"; a.t = 4.0; }
            }
        } elsif (a.state == "sink") {
            a.z = up_z + (low_z - up_z) * clamp01(1 - a.t / 3.0); a.pitch = -3;
            if (a.t <= 0) { a.state = "shallow"; a.t = W.uniform(20, 40); }
        } elsif (a.state == "shallow") {
            a.z = low_z; a.pitch = 0;
            if (a.t <= 0) { a.state = "rise"; a.t = 2.0; }
        } else {
            var t = clamp01(1 - a.t / 4.0);
            a.z = up_z + (deep_z - up_z) * t; a.pitch = -30 * math.sin(math.pi * t);
            if (a.t <= 0) { a.state = "down"; a.t = a.calf ? W.uniform(120, 300) : W.uniform(300, 900); }
        }
        if (a.blow_t > 0) a.blow_t -= dt;
    }
};
var draw = func(a, g) {
    var s = W.slot_root(a.kind, a.slot);
    var n = props.globals.getNode(s);
    var h = g.hdg * D2R;
    var x = g.c[0] + a.off[0] * math.cos(h) + a.off[1] * math.sin(h);
    var y = g.c[1] - a.off[0] * math.sin(h) + a.off[1] * math.cos(h);
    var vis = a.z > -SP[a.kind].half * (a.kind == "whale" ? a.len / MODEL_LEN : 1) - 3.0;
    var gp = W.to_geo([x, y, g.water + a.z]);
    n.setValues({ "latitude-deg": gp[0], "longitude-deg": gp[1], "elevation-ft": gp[2] / W.FT,
                  "heading-deg": g.hdg, "pitch-deg": a.pitch, "roll-deg": 0, "visible": vis ? 1 : 0, "id": a.id });
    if (a.kind == "whale") n.setValue("blow", a.blow_t > 0 ? 1 : 0);
    a.x = x; a.y = y;
};
var rule_check = func(a, g, ac) {
    var z = g.zone;
    if (!contains(z, "rule_m") or a.told) return;
    var dx = a.x - ac.pos[0]; var dy = a.y - ac.pos[1]; var dz = ac.agl;
    if (math.sqrt(dx * dx + dy * dy + dz * dz) > z.rule_m) return;
    if (!in_box(z.box, ac.lat, ac.lon) and !g.demo) return;
    a.told = 1;
    too_close += 1;
    setprop(ROOT ~ "/marine/too-close", too_close);
    logprint(LOG_INFO, "mga-wildlife: " ~ z.rule);
    if (W.p("announce-strikes", 1)) gui.popupTip(z.rule, 6);
};

var update = func(ac, e, dt) {
    if (W == nil) return;
    t_pop -= dt;
    if (t_pop <= 0) { populate(ac); t_pop = 2.0; publish(ac); }
    foreach (var gid; keys(groups)) {
        var g = groups[gid];
        step_group(g, dt);
        foreach (var a; agents) {
            if (a.gid != gid) continue;
            var dx = g.c[0] - ac.pos[0]; var dy = g.c[1] - ac.pos[1];
            breathe(a, g, ac, math.sqrt(dx * dx + dy * dy), dt);
            draw(a, g);
            rule_check(a, g, ac);
        }
    }
};
var publish = func(ac) {
    var n = { dolphin: 0, whale: 0 };
    var best = nil; var bd = 1e9;
    foreach (var a; agents) {
        n[a.kind] += 1;
        if (a.x == nil) continue;
        var dx = a.x - ac.pos[0]; var dy = a.y - ac.pos[1];
        var d = math.sqrt(dx * dx + dy * dy);
        if (d < bd) { bd = d; best = a; }
    }
    foreach (var k; KINDS) setprop(ROOT ~ "/count/" ~ k, n[k]);
    if (best == nil) { setprop(ROOT ~ "/nearest-sea/text", "none near you"); return; }
    var g = groups[best.gid];
    var brg = math.mod(math.atan2(best.x - ac.pos[0], best.y - ac.pos[1]) * R2D - ac.hdg + 540, 360) - 180;
    setprop(ROOT ~ "/nearest-sea/text", sprintf("%s%s, %d m, %d deg %s, %s", g.zone.name, best.calf ? " (calf)" : "",
        bd, math.abs(brg), brg >= 0 ? "right" : "left", best.state == "down" ? "under water" : "at the surface"));
};
var init = func(w) { W = w; };
