# mga-wildlife soaring birds: turkey vultures and black vultures over the south-eastern US (fgfs-mga,
# GPL-2.0-or-later), 2026-12-24. Loaded into namespace mgaWildlife_soaring after wildlife.nas; wildlife.nas
# calls update() every frame and shift() when its local frame re-centres.
#
# Why these: in the FAA's ranking of hazardous wildlife (AC 150/5200-32C, appendix B, strikes 2010-2022)
# black vultures are 4th and turkey vultures 8th, and both are common around Eastman and KEZM.
# How many and how high (Stolen 2000, Florida Field Naturalist 28:173, central Florida road counts at
# midday, 6 to 9 h after sunrise, in fair weather):
#  - turkey vultures 0.80 per km2 in the air, black vultures 0.43 per km2;
#  - turkey vultures low (0-50 m) 42% of the time, high (over 250 m) 17%, the rest between; black
#    vultures low 9%, high 58%;
#  - groups: black vultures 2.3 on average, turkey vultures 1.7; most often alone.
#  - turkey vultures more numerous in winter (migrants), fewer in spring; black vultures a little more in
#    summer and autumn. The month factors below are ESTIMATES read from that pattern.
# When: they soar on thermals, so they are up from mid-morning to late afternoon in sun, and stay on the
# roost in rain, at night and early in the morning. The sun-height and rain factors are ESTIMATES.
# Flight (field-guide values, ESTIMATES of a typical bird): circling in a thermal at about 10 m/s
# (turkey) or 11 m/s (black) on a 20 to 40 m radius, climbing about 1 m/s; gliding to the next thermal
# sinking about 1 m/s. Turkey vultures rock side to side ("teeter") on wings held in a V and seldom flap;
# black vultures flap in quick bursts between glides. A vulture closing on an aircraft dives and turns
# away once it is about 80 m off (ESTIMATE); its alert distance does not grow with the aircraft's speed,
# so fast aircraft often arrive first (DeVault et al. 2015, Proc. R. Soc. B 282:20142188).
# Strikes go to the same record as the other animals, under /sim/mga-wildlife/strike.

var W = nil;
var ROOT = "/sim/mga-wildlife";
var D2R = math.pi / 180; var R2D = 180 / math.pi;
var KINDS = ["tvulture", "bvulture"];
var SP = {
    "tvulture": { name: "turkey vulture", latin: "Cathartes aura", density: 0.80, group: 1.7,
                  alt_p: [0.42, 0.41, 0.17], speed: 10.0, climb: 1.0, sink: 1.0, radius: [22, 38],
                  span: 1.72, mass: 1.8, teeter: 6.0, flap_every: [90, 240], flap_n: 3, flap_hz: 2.2,
                  month: [1.3, 1.3, 0.75, 0.75, 0.75, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.3] },
    "bvulture": { name: "black vulture", latin: "Coragyps atratus", density: 0.43, group: 2.3,
                  alt_p: [0.094, 0.326, 0.58], speed: 11.0, climb: 1.0, sink: 1.1, radius: [20, 32],
                  span: 1.50, mass: 2.0, teeter: 1.5, flap_every: [15, 45], flap_n: 5, flap_hz: 4.0,
                  month: [0.9, 0.9, 0.9, 0.9, 0.9, 1.1, 1.1, 1.1, 1.1, 1.1, 1.1, 0.9] },
};
var BANDS = [[15, 50], [50, 250], [250, 700]];   # Stolen's low, medium and high classes (high capped here)
var LOAD_M = 2500;        # birds kept within this distance of the aircraft (horizontal)
var UNLOAD_M = 3200;
var ALERT_M = 80;

var agents = [];
var groups = {};
var next_id = 0;
var t_now = 0;
var t_pop = 0;
var strike_n = nil;

var clamp01 = func(x) { x < 0 ? 0 : (x > 1 ? 1 : x) };
var ramp = func(x, a, b) { var t = clamp01((x - a) / (b - a)); return t * t * (3 - 2 * t); };

var in_range = func(kind, lat, lon) {
    if (lon > -30 or lon < -170) return 0;
    if (lat < 30 and lon < -140) return 0;                 # Hawaii and the open Pacific: none
    if (kind == "tvulture") return lat > -55 and lat < 52;
    return lat > -45 and lat < 41;                         # black vulture: south-eastern US southward
};

var activity = func(kind, e, lat, lon) {
    if (!in_range(kind, lat, lon)) return 0;
    var m = int(e.month);
    if (lat < 0) m = math.mod(m + 5, 12) + 1;
    var month = (m >= 1 and m <= 12) ? SP[kind].month[m - 1] : 1;
    var thermals = ramp(e.sun_el, 12, 30);                 # little lift before mid-morning
    var dry = 1 - clamp01(e.rain * 4);
    var wind = e.wind > 15 ? 0.5 : 1;
    return thermals * dry * wind * month;
};

# ---- placing groups ------------------------------------------------------------------------------------------
var pick_band = func(sp) {
    var r = W.rand(); var k = r < sp.alt_p[0] ? 0 : (r < sp.alt_p[0] + sp.alt_p[1] ? 1 : 2);
    return W.uniform(BANDS[k][0], BANDS[k][1]);
};
var group_size = func(mean) {
    # geometric with this mean (most often 1, now and then several)
    var p = 1 / mean; var n = 1;
    while (W.rand() > p and n < 12) n += 1;
    return n;
};
var ground_at = func(x, y) {
    var g = W.to_geo([x, y, 0]);
    var gi = geodinfo(g[0], g[1]);
    return gi == nil ? nil : gi[0];
};
var new_group = func(kind, x, y) {
    var ground = ground_at(x, y);
    if (ground == nil) return nil;
    var sp = SP[kind];
    next_id += 1;
    var gid = kind ~ "-g" ~ next_id;
    var band = pick_band(sp);
    var g = { kind: kind, c: [x, y], ground: ground, band: band, t_ground: 2, mode: "circle",
              glide_hdg: 0, glide_left: 0, members: 0, demo: 0, dir: W.rand() < 0.5 ? -1 : 1 };
    groups[gid] = g;
    var n = group_size(sp.group);
    for (var k = 0; k < n; k += 1) {
        var slot = W.take_slot(kind);
        if (slot == nil) break;
        next_id += 1;
        var a = { id: kind ~ "-" ~ next_id, kind: kind, slot: slot, gid: gid,
                  th: W.uniform(0, 2 * math.pi), r: W.uniform(sp.radius[0], sp.radius[1]),
                  z: ground + band + W.uniform(-40, 40), pos: [x, y, 0], hdg: 0, bank: 0, pitch: 0,
                  vel: [0, 0, 0], dive: 0, unaware: 0, flap_t: W.uniform(sp.flap_every[0], sp.flap_every[1]), flap_k: -1,
                  teeter_ph: W.uniform(0, 2 * math.pi) };
        if (a.z < ground + 12) a.z = ground + 12;
        a.pos = [x + a.r * math.sin(a.th), y + a.r * math.cos(a.th), a.z];
        a.hdg = math.mod(a.th * R2D + 90 * g.dir + 360, 360);
        append(agents, a);
        g.members += 1;
    }
    if (!g.members) { delete(groups, gid); return nil; }
    return gid;
};
var remove_agent = func(a) {
    W.free_slot(a.kind, a.slot);
    var keep = [];
    foreach (var b; agents) if (b != a) append(keep, b);
    agents = keep;
    var g = groups[a.gid];
    if (g != nil) { g.members -= 1; if (g.members <= 0) delete(groups, a.gid); }
};
var clear_all = func {
    foreach (var a; agents) W.free_slot(a.kind, a.slot);
    agents = []; groups = {};
};
var shift = func(d) {
    foreach (var a; agents) a.pos = [a.pos[0] - d[0], a.pos[1] - d[1], a.pos[2]];
    foreach (var gid; keys(groups)) { var g = groups[gid]; g.c = [g.c[0] - d[0], g.c[1] - d[1]]; }
};

# Keep the number aloft near the aircraft at the real density for the time and weather: new groups come
# in at random places (filling the whole circle when there are too few, such as at start), groups beyond
# reach go. A parked aircraft keeps the same birds overhead.
var populate = func(ac, e) {
    var lat = getprop("/position/latitude-deg") or 0; var lon = getprop("/position/longitude-deg") or 0;
    var dens = W.p("bird-density", 1.0);
    foreach (var a; agents) {
        var dx = a.pos[0] - ac.pos[0]; var dy = a.pos[1] - ac.pos[1];
        var g = groups[a.gid];
        var far = (g != nil and g.demo) ? 2 * UNLOAD_M : UNLOAD_M;
        if (dx * dx + dy * dy > far * far) { remove_agent(a); continue; }
    }
    var area = math.pi * LOAD_M * LOAD_M / 1e6;
    foreach (var kind; KINDS) {
        var act = activity(kind, e, lat, lon);
        setprop(ROOT ~ "/act/" ~ kind, act);
        var want = SP[kind].density * area * act * dens;
        var have = 0;
        foreach (var a; agents) if (a.kind == kind and !(groups[a.gid] != nil and groups[a.gid].demo)) have += 1;
        if (act <= 0.01) {
            # no lift: they go down to the roost (taken out of the air over a few minutes)
            foreach (var a; agents)
                if (a.kind == kind and !(groups[a.gid] != nil and groups[a.gid].demo) and W.rand() < 0.01) remove_agent(a);
            continue;
        }
        var tries = 0;
        while (have < want - SP[kind].group / 2 and tries < 3) {
            tries += 1;
            var r = LOAD_M * math.sqrt(W.rand()); var b = W.uniform(0, 2 * math.pi);
            var gid = new_group(kind, ac.pos[0] + r * math.sin(b), ac.pos[1] + r * math.cos(b));
            if (gid != nil) have += groups[gid].members;
        }
    }
};

# ---- flight -----------------------------------------------------------------------------------------------------
var step_group = func(g, wind, dt) {
    # the thermal drifts with the wind
    g.c = [g.c[0] + wind[0] * dt, g.c[1] + wind[1] * dt];
    g.t_ground -= dt;
    if (g.t_ground <= 0) { var h = ground_at(g.c[0], g.c[1]); if (h != nil) g.ground = h; g.t_ground = 2; }
};
# Each bird flies its own path: steady airspeed, turn rate limited to a 45 degree bank, carried by the wind,
# its position only ever moved by its velocity. In a thermal it steers onto a circle round the thermal's
# centre; gliding, it holds the group's heading.
var MAX_TURN = 9.81 / 10.0 * R2D;        # deg/s at 45 degrees of bank and 10 m/s
var step_bird = func(a, g, ac, wind, dt) {
    var sp = SP[a.kind];
    var top = g.ground + g.band + 40; var bottom = g.ground + g.band - 40;
    if (bottom < g.ground + 12) bottom = g.ground + 12;
    var want = a.hdg;
    if (g.mode == "circle") {
        var ox = a.pos[0] - g.c[0]; var oy = a.pos[1] - g.c[1];
        var d = math.sqrt(ox * ox + oy * oy) + 1e-6;
        var tangent = math.atan2(g.dir * oy, -g.dir * ox) * R2D;      # along the circle in the turn's direction
        var err = (d - a.r) * 2.0; err = err > 70 ? 70 : (err < -70 ? -70 : err);
        want = tangent + g.dir * err;
        a.z += sp.climb * dt;
    } else {
        want = g.glide_hdg;
        a.z -= sp.sink * dt;
    }
    # Escape: dive and turn away from a closing aircraft inside the alert distance.
    var rx = a.pos[0] - ac.pos[0]; var ry = a.pos[1] - ac.pos[1]; var rz = a.z - ac.pos[2];
    var dist = math.sqrt(rx * rx + ry * ry + rz * rz);
    var closing = -(rx * ac.vel[0] + ry * ac.vel[1] + rz * ac.vel[2]) / (dist + 1e-6);
    if (dist < ALERT_M and closing > 5 and !a.unaware) a.dive = 4.0;
    if (a.dive > 0) {
        a.z -= 3.5 * dt;
        a.dive -= dt;
        want = math.atan2(rx, ry) * R2D;          # away from the aircraft
    }
    var dh = math.mod(want - a.hdg + 540, 360) - 180;
    var lim = MAX_TURN * dt;
    dh = dh > lim ? lim : (dh < -lim ? -lim : dh);
    a.hdg = math.mod(a.hdg + dh + 360, 360);
    var rate = dt > 0 ? dh / dt * D2R : 0;
    var bank = math.atan2(sp.speed * rate, 9.81) * R2D;
    a.bank += (bank - a.bank) * (dt * 3 < 1 ? dt * 3 : 1);
    var h = a.hdg * D2R;
    var vz = g.mode == "circle" ? sp.climb : -sp.sink;
    if (a.dive > 0) vz -= 3.5;
    a.vel = [sp.speed * math.sin(h) + wind[0], sp.speed * math.cos(h) + wind[1], vz];
    if (a.z < g.ground + 8) a.z = g.ground + 8;
    a.pos = [a.pos[0] + a.vel[0] * dt, a.pos[1] + a.vel[1] * dt, a.z];
    return [top, bottom];
};
var flap = func(a, sp, dt) {
    if (a.flap_k < 0) {
        a.flap_t -= dt;
        if (a.flap_t <= 0 or a.dive > 0) { a.flap_k = 0; a.flap_t = 0; }
        return 0;
    }
    a.flap_t += dt;
    var beats = a.flap_t * sp.flap_hz;
    if (beats >= sp.flap_n) { a.flap_k = -1; a.flap_t = W.uniform(sp.flap_every[0], sp.flap_every[1]); return 0; }
    return 28 * math.sin(2 * math.pi * beats);
};

# ---- contacts --------------------------------------------------------------------------------------------------
var check_strike = func(a, ac, prev) {
    if (prev == nil) return 0;
    var qx = ac.pos[0] - prev[0]; var qy = ac.pos[1] - prev[1]; var qz = ac.pos[2] - prev[2];
    var L2 = qx * qx + qy * qy + qz * qz;
    var t = L2 > 1e-6 ? ((a.pos[0] - prev[0]) * qx + (a.pos[1] - prev[1]) * qy + (a.pos[2] - prev[2]) * qz) / L2 : 1;
    t = t < 0 ? 0 : (t > 1 ? 1 : t);
    var rx = a.pos[0] - (prev[0] + t * qx); var ry = a.pos[1] - (prev[1] + t * qy); var rz = a.pos[2] - (prev[2] + t * qz);
    var reach = W.ac_radius() + SP[a.kind].span / 2;
    var horiz = math.sqrt(rx * rx + ry * ry);
    if (horiz > reach or math.abs(rz) * W.VERT_SQUASH > reach) return 0;
    var h = ac.hdg * D2R;
    var fwd = rx * math.sin(h) + ry * math.cos(h);
    var right = rx * math.cos(h) - ry * math.sin(h);
    if (math.abs(fwd) > 4) return 0;
    var loc = W.body_location([rx, ry, rz], ac);
    var dv = [ac.vel[0] - a.vel[0], ac.vel[1] - a.vel[1], ac.vel[2] - a.vel[2]];
    var vrel = math.sqrt(dv[0] * dv[0] + dv[1] * dv[1] + dv[2] * dv[2]);
    var sp = SP[a.kind];
    if (strike_n == nil) strike_n = props.globals.getNode(ROOT ~ "/strike", 1);
    var n = (strike_n.getValue("count") or 0) + 1;
    strike_n.setValues({
        "count": n,
        "last/species": sp.latin,
        "last/common-name": sp.name,
        "last/mass-kg": sp.mass,
        "last/relative-speed-mps": vrel,
        "last/kinetic-energy-j": 0.5 * sp.mass * vrel * vrel,
        "last/location": loc,
        "last/time-sec": getprop("/sim/time/elapsed-sec"),
        "last/agl-m": ac.agl,
        "last/ias-kt": getprop("/velocities/airspeed-kt") or 0,
        "last/ground": 0,
    });
    strike_n.getNode("signal", 1).setIntValue(n);
    logprint(LOG_INFO, sprintf("mga-wildlife: bird strike, %s, %s, %.0f m/s, %.0f J", sp.name, loc, vrel, 0.5 * sp.mass * vrel * vrel));
    if (W.p("announce-strikes", 1)) gui.popupTip(sprintf("Bird strike: %s (%s)", sp.name, loc), 4);
    return 1;
};

# ---- drawing ------------------------------------------------------------------------------------------------------
var draw = func(a, dt) {
    var sp = SP[a.kind];
    var node = props.globals.getNode(W.slot_root(a.kind, a.slot), 1);
    a.teeter_ph += dt * 2 * math.pi * 0.7;
    var roll = a.bank + sp.teeter * math.sin(a.teeter_ph);
    var g = W.to_geo(a.pos);
    var es = 1;
    if (W.view_pos != nil) {
        var dx = a.pos[0] - W.view_pos[0]; var dy = a.pos[1] - W.view_pos[1]; var dz = a.pos[2] - W.view_pos[2];
        var d = math.sqrt(dx * dx + dy * dy + dz * dz);
        es = d * W.EYE_PX * W.px_rad / sp.span;
        es = es < 1 ? 1 : (es > W.EYE_MAX ? W.EYE_MAX : es);
    }
    node.setValues({ "latitude-deg": g[0], "longitude-deg": g[1], "elevation-ft": g[2] / W.FT,
                     "heading-deg": a.hdg, "pitch-deg": a.dive > 0 ? -15 : 0, "roll-deg": roll,
                     "flap-deg": flap(a, sp, dt), "eye-scale": es, "visible": 1, "id": a.id, "t": t_now });
};

# ---- per frame ---------------------------------------------------------------------------------------------------
var ac_prev = nil;
var update = func(ac, e, dt) {
    if (W == nil) return;
    t_now += dt;
    t_pop -= dt;
    if (t_pop <= 0 and e != nil) { populate(ac, e); t_pop = 2.0; publish(ac); }
    var wind = W.wind_vector();
    foreach (var gid; keys(groups)) step_group(groups[gid], wind, dt);
    var gone = [];
    var tops = {};
    foreach (var a; agents) {
        var g = groups[a.gid];
        if (g == nil) { append(gone, a); continue; }
        var tb = step_bird(a, g, ac, wind, dt);
        # the group's mode follows its first member: up to the top of the band, then glide on to the next
        # thermal (600 to 1500 m away, roughly downwind or anywhere), down to the bottom of the band
        if (!contains(tops, a.gid)) {
            tops[a.gid] = 1;
            if (g.mode == "glide") g.glide_left -= SP[g.kind].speed * dt;
            if (g.mode == "circle" and a.z >= tb[0]) {
                g.mode = "glide"; g.glide_left = W.uniform(600, 1500);
                var down = math.atan2(wind[0], wind[1]) * R2D;
                g.glide_hdg = math.mod((W.rand() < 0.5 ? down : W.uniform(0, 360)) + W.uniform(-40, 40) + 360, 360);
            } elsif (g.mode == "glide" and (a.z <= tb[1] or g.glide_left <= 0)) {
                # a new thermal just ahead of the leader
                g.mode = "circle"; g.dir = W.rand() < 0.5 ? -1 : 1;
                var h = a.hdg * D2R;
                g.c = [a.pos[0] + 30 * math.sin(h), a.pos[1] + 30 * math.cos(h)];
            }
        }
        if (check_strike(a, ac, ac_prev)) { append(gone, a); continue; }
        draw(a, dt);
    }
    foreach (var a; gone) remove_agent(a);
    ac_prev = [ac.pos[0], ac.pos[1], ac.pos[2]];
};

# Count and the nearest one, for the Wildlife window.
var publish = func(ac) {
    var n = { "tvulture": 0, "bvulture": 0 };
    var best = nil; var bd = 1e9;
    foreach (var a; agents) {
        n[a.kind] += 1;
        var dx = a.pos[0] - ac.pos[0]; var dy = a.pos[1] - ac.pos[1]; var dz = a.pos[2] - ac.pos[2];
        var d = math.sqrt(dx * dx + dy * dy + dz * dz);
        if (d < bd) { bd = d; best = a; }
    }
    foreach (var k; KINDS) setprop(ROOT ~ "/count/" ~ k, n[k]);
    if (best == nil) { setprop(ROOT ~ "/nearest-soaring/text", "none up near you"); return; }
    var brg = math.mod(math.atan2(best.pos[0] - ac.pos[0], best.pos[1] - ac.pos[1]) * R2D - ac.hdg + 540, 360) - 180;
    var side = math.abs(brg) < 15 ? "ahead" : (math.abs(brg) > 165 ? "behind"
        : sprintf("%d deg %s", math.abs(brg), brg > 0 ? "right" : "left"));
    var above = (best.pos[2] - ac.pos[2]) * 3.28084;
    setprop(ROOT ~ "/nearest-soaring/text", sprintf("%s, %d m, %s, %s %d ft", SP[best.kind].name, bd, side,
        above >= 0 ? "above by" : "below by", math.abs(above)));
};

# Public: the Wildlife window's test button (a group circling 300 m ahead at your height).
var place_test = func(kind, lat, lon, alt_m) {
    var p = W.to_local(lat, lon, alt_m);
    var gid = new_group(kind, p[0], p[1]);
    if (gid == nil) return nil;
    var g = groups[gid];
    g.demo = 1;
    g.band = alt_m - g.ground;
    if (g.band < 20) g.band = 20;
    foreach (var a; agents) if (a.gid == gid) { a.z = g.ground + g.band; a.pos = [a.pos[0], a.pos[1], a.z]; }
    return gid;
};

# Bench only: one vulture gliding head-on into the aircraft's path, unaware of it, to exercise the strike
# record (wildlife-probe calls this once after takeoff).
var place_head_on = func(kind, ac_lat, ac_lon, hdg, alt_m, dist_m, closing_mps, vz_mps) {
    var c = geo.Coord.new().set_latlon(ac_lat, ac_lon, 0).apply_course_distance(hdg, dist_m);
    var t = dist_m / closing_mps;
    var meet = alt_m + vz_mps * t + SP[kind].sink * t;
    var gid = place_test(kind, c.lat(), c.lon(), meet);
    if (gid == nil) return nil;
    var g = groups[gid];
    # band stays where place_test put it (the meeting height), so the glide does not end at once
    g.mode = "glide"; g.glide_hdg = math.mod(hdg + 180, 360); g.glide_left = 5000;
    var p = W.to_local(c.lat(), c.lon(), meet);
    foreach (var a; agents) if (a.gid == gid) { a.pos = [p[0], p[1], meet]; a.z = meet; a.hdg = g.glide_hdg; a.unaware = 1; }
    return gid;
};

var init = func(w) { W = w; };
