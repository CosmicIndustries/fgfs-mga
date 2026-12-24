# mga-wildlife ground animals: white-tailed deer, coyotes and southern leopard frogs near your aircraft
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
var KINDS = ["deer", "coyote", "frog"];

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
var t_now = 0;
var frame_n = 0;
var fled = 0;             # animals that have run from the aircraft this flight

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
    return lat > 25 and lat < 41 and lon > -100 and lon < -73;
};
var range_lat = 0; var range_lon = 0;

# ---- when they are out ---------------------------------------------------------------------------------
var activity = func(kind, e) {
    if (!in_range(kind, range_lat, range_lon)) return 0;
    if (kind == "deer") return max3(bell(e.sun_el, -3, 9), 0.4 * (1 - ramp(e.sun_el, -10, 0)), 0.08);
    if (kind == "coyote") return max3(bell(e.sun_el, -6, 10), 0.8 * (1 - ramp(e.sun_el, -12, -4)), 0.1);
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
    if (text == nil or size(err)) { fence_note = "fence file not readable"; return; }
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
              flee_hdg: 0, antlers: 0, jump_t: 0, hop_t: -1, hop_from: nil, hop_hdg: 0, cls: "" };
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
        if (a != nil) placed += 1;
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
    geo_budget = 4;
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
var think = func(a, ac, dt) {
    var sp = SP[a.kind];
    var g = groups[a.gid];
    var dx = a.pos[0] - ac.pos[0]; var dy = a.pos[1] - ac.pos[1];
    var d = math.sqrt(dx * dx + dy * dy);
    var acv = math.sqrt(ac.vel[0] * ac.vel[0] + ac.vel[1] * ac.vel[1]);
    var low = ac.agl < 150;
    a.t_state -= dt;
    # notice the aircraft: moving, or close; above 150 m it is only a noise in the sky
    if (!a.aware and low and d < a.notice and (acv > 3 or d < 60)) {
        a.aware = 1;
        a.fid = a.fid_frac * d;           # flight initiation distance from where it first noticed
        if (a.state != "flee") { a.state = "alert"; a.t_state = 30; }
    }
    if (a.aware and a.state != "flee" and (d < a.fid or d < 20)) {
        # Flee away from the aircraft's path; some bolt across it (deer do, unpredictably).
        var away = math.atan2(dx, dy) * R2D;
        if (acv > 3) {
            var trk = math.atan2(ac.vel[0], ac.vel[1]) * R2D;
            var side = angdiff(away, trk) >= 0 ? 1 : -1;
            if (W.rand() < sp.cross_chance) side = -side;
            away = trk + side * W.uniform(55, 100);
        }
        a.flee_hdg = math.mod(away + 360, 360);
        a.state = "flee";
        fled += 1;
        setprop(ROOT ~ "/ground/fled", fled);
        a.t_state = W.uniform(6, 12);
    }
    if (a.state == "flee") {
        a.want_hdg = a.flee_hdg;
        a.want_speed = sp.run * (0.85 + 0.15 * W.rand());
        if (a.t_state <= 0 and d > a.notice) { a.state = "graze"; a.aware = 0; a.t_state = W.uniform(3, 8); }
        return;
    }
    if (a.state == "alert") {
        a.want_speed = 0;
        a.want_hdg = math.mod(math.atan2(-dx, -dy) * R2D + 360, 360);   # face the noise
        if (d > a.notice * 1.3 or a.t_state <= 0) { a.state = a.kind == "coyote" ? "roam" : "graze"; a.aware = 0; a.t_state = W.uniform(3, 8); }
        return;
    }
    # graze or roam, staying near home
    var hx = g.home[0] - a.pos[0]; var hy = g.home[1] - a.pos[1];
    var hd = math.sqrt(hx * hx + hy * hy);
    if (a.t_state <= 0) {
        if (a.kind == "deer") {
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
    if (a.speed > 0.01) {
        var h = a.hdg * D2R;
        var nx = a.pos[0] + a.speed * dt * math.sin(h);
        var ny = a.pos[1] + a.speed * dt * math.cos(h);
        var s = fence_block(a, nx, ny);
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
    if (a.kind == "frog") {
        var hip = 0; var knee = 0;
        if (a.hop_t >= 0) {
            var t = a.hop_t / HOP_T;
            var sn = math.sin(math.pi * t);
            hip = -70 * sn; knee = -60 * sn; bob = 0.15 * sn; pitch = 20 * math.cos(math.pi * t);
        }
        node.setValues({ "leg-hl/hip-deg": hip, "leg-hr/hip-deg": hip, "leg-hl/knee-deg": knee, "leg-hr/knee-deg": knee });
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
    if (ac.agl > 8 or a.kind == "frog") return 0;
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
    if (low_pt > SP[a.kind].height) return 0;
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
        "last/ground": 1,
    });
    strike_n.getNode("signal", 1).setIntValue(n);
    logprint(LOG_INFO, sprintf("mga-wildlife: ground strike, %s, %s, %.0f m/s", SP[a.kind].name, loc, vrel));
    if (W.p("announce-strikes", 1)) gui.popupTip(sprintf("Wildlife strike: %s (%s)", SP[a.kind].name, loc), 4);
    return 1;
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
    if (t_pop <= 0 and e != nil) { populate(ac, e); t_pop = 1.0; publish(ac); }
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
    var n = { "deer": 0, "coyote": 0, "frog": 0 };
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
