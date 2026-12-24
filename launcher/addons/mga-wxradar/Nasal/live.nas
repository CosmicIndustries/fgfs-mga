# mga-wxradar: returns from FlightGear's own weather (fgfs-mga, GPL-2.0-or-later), 2026-12-23.
#
# A weather radar sees precipitation, not cloud: an X-band set gets nothing from cloud droplets and a strong
# echo from rain, hail and wet snow. So the live picture is built from where FlightGear makes it rain or snow:
#
#   Advanced Weather running: its effect volumes that carry rain or snow (local_weather.effectVolumeArray).
#     These are the same volumes that start FlightGear's rain and snow when you fly into them, placed with
#     the clouds they belong to: the 0-20,000 ft columns under each cumulonimbus, the rain under a rain-cloud
#     layer, the showers under cumulus congestus. Shapes: 1 circle (r1), 2 ellipse (r1, r2, phi), 3 rectangle
#     (half-sides r1, r2, phi); heights in feet MSL. They move with Advanced Weather's wind, so the picture does.
#   Otherwise (basic weather / METAR): FlightGear rains the same everywhere around you (/environment/rain-norm,
#     snow-norm), from the surface to the top of the cloud layers, so the radar sees rain in every direction,
#     fading with range as the rain soaks up the beam. No cells: basic weather has none to show.
#
# Reflectivity: FlightGear's 0-1 rain value is turned into a rain rate using the US National Weather Service
# intensity classes (light up to 2.5 mm/h, moderate 2.6-7.6 mm/h, heavy above), with 1/3 and 2/3 as the class
# boundaries (FlightGear's METAR -RA / RA / +RA), and 50 mm/h at 1.0 (our choice for a thunderstorm core).
# Then Z = 200 R^1.6 (Marshall-Palmer) for rain and Z = 2000 R^2 for snow, dBZ = 10 log10 Z.
# Attenuation: ITU-R P.838-3 at 10 GHz (k = 0.01217 R^1.2571 dB/km one way), two ways through every volume
# before the gate. Beam: 3 deg, its height with the 4/3-earth curve, and a storm that fills only part of the
# beam's height returns that part (beam filling). Not modelled: ground clutter, side lobes, Doppler.
# Only reads: nothing here changes FlightGear's weather.
#
# Inside a volume (2026-12-24, the user: "i dont thimnl clouds render as cubes", "the radar data is wrong").
# Advanced Weather gives each volume one rain value from edge to edge (a rain layer is two nested squares,
# 40 and 32 km), which drawn as it is shows boxes no radar ever sees. FlightGear says nothing about where in
# its volume the rain is heavier, so that part is ours: the rain rate falls to nothing toward the volume's
# edge (over most of the radius for a storm column, so it has a core; over the outer 30 percent, at most
# 6 km, for a layer), the edge is ragged and the corners round, and the rate varies across the volume in
# patches 2 to 7 km across (a fixed pattern that moves with the volume; away from the edge it averages the
# volume's own rate, and no patch is more than 1.6 times it).
# Nothing is drawn outside a volume. The beam is 3 degrees wide: each gate is the antenna-weighted mean of
# three rays across it (two-way pattern, 0.41 at 1.2 degrees off), so far edges blur as the beam widens, and
# the beam loses 2-way ITU-R attenuation through the rain it has crossed on its way out, gate by gate.

var RE43 = 6371000.0 * 4 / 3;          # effective earth radius for the beam (standard refraction)
var KT_A = 0.01217; var KT_B = 1.2571; # ITU-R P.838-3, 10 GHz, horizontal polarisation
var FT2M = 0.3048;

# rain rate (mm/h) for FlightGear's 0-1 precipitation value: log-linear between the class anchors
var RAIN_ANCHORS = [[0.0, 0.25], [1 / 3, 2.5], [2 / 3, 7.6], [1.0, 50.0]];
var SNOW_ANCHORS = [[0.0, 0.1], [1 / 3, 1.0], [2 / 3, 2.5], [1.0, 5.0]];   # water equivalent, our estimate

var rateFor = func(v, anchors) {
    if (v == nil or v <= 0) return 0;
    if (v > 1) v = (v > 3 ? 3 : v) / 3;        # a METAR intensity class (1 light, 2 moderate, 3 heavy)
    for (var i = 1; i < size(anchors); i += 1) {
        var a = anchors[i - 1]; var b = anchors[i];
        if (v <= b[0]) {
            var f = (v - a[0]) / (b[0] - a[0]);
            return math.exp(math.ln(a[1]) + f * (math.ln(b[1]) - math.ln(a[1])));
        }
    }
    return anchors[size(anchors) - 1][1];
};
var dbzRain = func(r) { return r <= 0 ? -99 : 10 * math.log10(200 * math.pow(r, 1.6)); };
var dbzSnow = func(r) { return r <= 0 ? -99 : 10 * math.log10(2000 * r * r); };
var attenFor = func(r) { return r <= 0 ? 0 : KT_A * math.pow(r, KT_B); };

# Precipitation region: {poly: [[east, north], ...] convex, counter-clockwise, metres from the aircraft;
# base, top: m MSL; dbz; atten (dB/km one way); kind; id}
var regionFromValues = func(poly, baseM, topM, rain, snow, id, anchor=nil) {
    var rr = rateFor(rain, RAIN_ANCHORS);
    var sr = rateFor(snow, SNOW_ANCHORS);
    if (rr <= 0 and sr <= 0) return nil;
    var dz = rr > 0 ? dbzRain(rr) : -99;
    var ds = sr > 0 ? dbzSnow(sr) : -99;
    var rg = {poly: poly, base: baseM, top: topM, dbz: dz > ds ? dz : ds, atten: attenFor(rr) + attenFor(sr) * 0.1,
              kind: dz >= ds ? "rain" : "snow", id: id, rate: rr > 0 ? rr : sr, rrain: rr, rsnow: sr};
    prepareShape(rg, anchor);
    return rg;
};

# Edges as inward unit normals, the centre, the inner size and the fade width, for depthIn.
var prepareShape = func(rg, anchor) {
    var poly = rg.poly; var np = size(poly);
    var ce = 0; var cn = 0;
    foreach (var p; poly) { ce += p[0]; cn += p[1]; }
    ce /= np; cn /= np;
    var edges = [];
    for (var i = 0; i < np; i += 1) {
        var a = poly[i]; var b = poly[math.mod(i + 1, np)];
        var ex = b[0] - a[0]; var ey = b[1] - a[1];
        var L = math.sqrt(ex * ex + ey * ey); if (L < 1e-6) continue;
        append(edges, [a[0], a[1], -ey / L, ex / L]);     # inward normal of a counter-clockwise edge
    }
    rg.edges = edges;
    # a circle (all corners the same distance from the centre): its depth is one square root
    var r0 = math.sqrt((poly[0][0] - ce) * (poly[0][0] - ce) + (poly[0][1] - cn) * (poly[0][1] - cn));
    var round = np > 8;
    foreach (var p; poly) {
        var r = math.sqrt((p[0] - ce) * (p[0] - ce) + (p[1] - cn) * (p[1] - cn));
        if (math.abs(r - r0) > 0.001 * r0) round = 0;
    }
    rg.circle = round ? [ce, cn, r0 * math.cos(math.pi / np)] : nil;
    var inr = 1e12;
    foreach (var e; edges) { var d = (ce - e[0]) * e[2] + (cn - e[1]) * e[3]; if (d < inr) inr = d; }
    rg.inr = inr;
    var w = (np > 4) ? 0.8 * inr : 0.3 * inr;           # storm columns (circles, ellipses) peak in the middle
    if (np <= 4 and w > 6000) w = 6000;
    if (w < 500) w = 500;
    rg.w = w;
    rg.anchor = anchor == nil ? [ce, cn] : anchor;
    var h = 0; var sid = "" ~ rg.id; for (var i = 0; i < size(sid); i += 1) h = math.mod(h * 31 + sid[i], 9973);
    rg.seed = h;                                         # liveRegions gives each Advanced Weather volume its own
};

# Distance (m) from a point to the volume's edge; <= 0 outside. A rectangle's corners are rounded (a soft
# minimum of the distances to its edges, which only differs from the plain one where two edges are close);
# circles and ellipses are round already.
var depthIn = func(rg, x, y) {
    if (rg.circle != nil) {
        var dx = x - rg.circle[0]; var dy = y - rg.circle[1];
        return rg.circle[2] - math.sqrt(dx * dx + dy * dy);
    }
    var k = rg.w / 3; var sum = 0; var hard = 1e12;
    var soft = size(rg.edges) <= 4;
    foreach (var e; rg.edges) {
        var d = (x - e[0]) * e[2] + (y - e[1]) * e[3];
        if (d < hard) hard = d;
        if (soft and d < 8 * k) sum += math.exp(-d / k);
    }
    if (hard <= 0 or !soft or sum <= 0) return hard;
    var sd = -k * math.ln(sum);
    return sd < hard ? sd : hard;
};

# Smooth value noise, -1..1, in patches about L metres across, fixed to the weather (the region's anchor).
var hash2 = func(i, j, seed) {
    var v = math.sin(i * 127.1 + j * 311.7 + seed * 74.7) * 43758.5453;
    return v - math.floor(v);
};
var noise = func(x, y, L, seed) {
    var u = x / L; var v = y / L;
    var i = math.floor(u); var j = math.floor(v);
    var fu = u - i; var fv = v - j;
    fu = fu * fu * (3 - 2 * fu); fv = fv * fv * (3 - 2 * fv);
    var a = hash2(i, j, seed); var b = hash2(i + 1, j, seed);
    var c = hash2(i, j + 1, seed); var d = hash2(i + 1, j + 1, seed);
    var top = a + (b - a) * fu; var bot = c + (d - c) * fu;
    return 2 * (top + (bot - top) * fv) - 1;
};
var TEXTURE = 1.2;       # rate factor exp(1.2 n): about +/- 3 dB in most of a volume, +/- 8 dB at the extremes
var TEXTURE_MEAN = 1.05; # with the 1.6 cap, the patches then average to FlightGear's rate (measured over 80,000 points)
var SHARE_MAX = 1.6;     # a patch is at most 1.6 times FlightGear's rate (+3 dB): heavier spots, no new storms

# The two patterns (rain patches and where the edge stops) at a point of the volume's own frame. Worked out
# on a 400 m grid and kept, then interpolated, so a sweep costs a few table looks per gate instead of a
# dozen sines: the patterns are 2 km and larger, so the grid loses nothing the screen can show.
var GRID = 400;
var gridCache = {}; var gridCount = 0;
var gridNode = func(seed, i, j) {
    var tab = gridCache[seed];
    if (tab == nil) { tab = {}; gridCache[seed] = tab; }
    var key = i * 100003 + j;
    var v = tab[key];
    if (v != nil) return v;
    var x = i * GRID; var y = j * GRID;
    var nr = 1.6 * (0.6 * noise(x, y, 6000, seed + 17) + 0.4 * noise(x, y, 2000, seed + 23));
    if (nr > 1) nr = 1; if (nr < -1) nr = -1;
    var n = 0.65 * noise(x, y, 7000, seed) + 0.35 * noise(x, y, 2500, seed + 5);
    v = [math.exp(TEXTURE * n) / TEXTURE_MEAN, 0.15 + 0.55 * (0.5 + 0.5 * nr)];
    tab[key] = v;
    gridCount += 1;
    if (gridCount > 80000) { gridCache = {}; gridCount = 0; }   # a long flight through many volumes
    return v;
};
var patterns = func(seed, ax, ay) {
    var u = ax / GRID; var w = ay / GRID;
    var i = math.floor(u); var j = math.floor(w);
    var fu = u - i; var fw = w - j;
    var tab = gridCache[seed];
    var k = i * 100003 + j;
    var a = nil; var b = nil; var c = nil; var d = nil;
    if (tab != nil) { a = tab[k]; b = tab[k + 100003]; c = tab[k + 1]; d = tab[k + 100004]; }
    if (a == nil) a = gridNode(seed, i, j);
    if (b == nil) b = gridNode(seed, i + 1, j);
    if (c == nil) c = gridNode(seed, i, j + 1);
    if (d == nil) d = gridNode(seed, i + 1, j + 1);
    var t0 = a[0] + (b[0] - a[0]) * fu; var t1 = c[0] + (d[0] - c[0]) * fu;
    var r0 = a[1] + (b[1] - a[1]) * fu; var r1 = c[1] + (d[1] - c[1]) * fu;
    return [t0 + (t1 - t0) * fw, r0 + (r1 - r0) * fw];
};

# Share (0 to 1.6) of the volume's rain rate at a point (x, y), local metres from the aircraft.
#   fade: the rate falls to nothing toward the edge over the fade width w (smoothstep), and stops between
#         15 and 70 percent of w in from the edge, varying along it in bays and tongues 2 to 6 km across,
#         so no straight side of the box is left
#   patches: exp(1.2 n) of smooth noise n in patches 2.5 and 7 km across, divided so it averages 1
var rateShare = func(rg, x, y, p=nil) {
    var dep = depthIn(rg, x, y);
    if (dep <= 0) return 0;
    if (p == nil) p = patterns(rg.seed, x - rg.anchor[0], y - rg.anchor[1]);
    var t = (dep - rg.w * p[1]) / rg.w;
    if (t <= 0) return 0;
    if (t > 1) t = 1;
    var share = t * t * (3 - 2 * t) * p[0];
    return share > SHARE_MAX ? SHARE_MAX : share;
};

# Linear reflectivity Z (mm6/m3) and one-way attenuation (dB/km) of a region where its rate is scaled by f:
# Z = 200 R^1.6 (rain), 2000 R^2 (snow), the larger; attenuation as attenFor.
var localEcho = func(rg, f, withAtten=1) {
    if (f <= 0) return nil;
    var rr = rg.rrain * f; var sr = rg.rsnow * f;
    var zr = rr > 0 ? 200 * math.pow(rr, 1.6) : 0;
    var zs = sr > 0 ? 2000 * sr * sr : 0;
    if (!withAtten) return [zr > zs ? zr : zs, 0];
    return [zr > zs ? zr : zs, (rr > 0 ? KT_A * math.pow(rr, KT_B) : 0) + (sr > 0 ? KT_A * math.pow(sr, KT_B) * 0.1 : 0)];
};

# polygon for an Advanced Weather shape, in local east/north metres from the aircraft
var shapePoly = func(geometry, east, north, r1, r2, phiDeg) {
    var pts = [];
    if (geometry == 1) {
        for (var k = 0; k < 16; k += 1) { var a = k * 2 * math.pi / 16; append(pts, [east + r1 * math.cos(a), north + r1 * math.sin(a)]); }
        return pts;
    }
    var phi = phiDeg * math.pi / 180;
    var c = math.cos(phi); var s = math.sin(phi);
    # Advanced Weather rotates its shape's own x (east) and y (north) by phi: x' = x cos - y sin, y' = x sin + y cos
    # turns world into shape coordinates, so shape to world is the inverse rotation.
    var toWorld = func(x, y) { return [east + x * c + y * s, north - x * s + y * c]; };
    if (geometry == 2) {
        for (var k = 0; k < 16; k += 1) { var a = k * 2 * math.pi / 16; append(pts, toWorld(r1 * math.cos(a), r2 * math.sin(a))); }
    } else {
        foreach (var q; [[r1, r2], [-r1, r2], [-r1, -r2], [r1, -r2]]) append(pts, toWorld(q[0], q[1]));
    }
    # keep counter-clockwise (the rotation can mirror nothing, but make sure)
    var area = 0;
    forindex (var i; pts) { var p = pts[i]; var q = pts[math.mod(i + 1, size(pts))]; area += p[0] * q[1] - q[0] * p[1]; }
    if (area < 0) { var rev = []; for (var i = size(pts) - 1; i >= 0; i -= 1) append(rev, pts[i]); pts = rev; }
    return pts;
};

var awRunning = func {
    if (!contains(globals, "local_weather")) return 0;
    var lw = globals["local_weather"];
    return contains(lw, "local_weather_running_flag") and lw.local_weather_running_flag == 1 and contains(lw, "effectVolumeArray");
};

# Is FlightGear's weather the real weather now? A live METAR it fetched and still holds, or set weather.
# /environment/realwx/metar[0] only names the node FlightGear fills for the nearest station (by default
# /environment/metar[0], Environment/environment.xml); that node holds station-id, valid, time-to-live and
# failure (src/Environment/realwx_ctrl.cxx).
var weatherSource = func {
    if (!getprop("/environment/realwx/enabled")) return "set weather";
    var path = getprop("/environment/realwx/metar[0]") or "/environment/metar[0]";
    var m = props.globals.getNode(path);
    var stn = m == nil ? "" : (m.getValue("station-id") or "");
    if (m == nil or m.getValue("failure") or !m.getValue("valid") or (m.getValue("time-to-live") or 0) <= 0)
        return "set weather: no live METAR" ~ (stn != "" ? " from " ~ stn : "");
    return "METAR " ~ stn;
};

# Regions from FlightGear's weather now, and a short description of the source for the screen.
var liveRegions = func(maxRangeM) {
    var out = [];
    var ac = geo.aircraft_position();
    if (awRunning()) {
        var lw = globals["local_weather"];
        var n = 0;
        foreach (var ev; lw.effectVolumeArray) {
            var rain = (contains(ev, "rain_flag") and ev.rain_flag) ? ev.rain : -1;
            var snow = (contains(ev, "snow_flag") and ev.snow_flag) ? ev.snow : -1;
            if (rain <= 0 and snow <= 0) continue;
            var p = geo.Coord.new().set_latlon(ev.lat, ev.lon, 0);
            var d = ac.distance_to(p);
            var reach = ev.r1 > ev.r2 ? ev.r1 : ev.r2;
            if (ev.geometry == 3) reach = reach * 1.42;
            if (d - reach > maxRangeM) continue;
            var crs = ac.course_to(p) * math.pi / 180;
            var poly = shapePoly(ev.geometry, d * math.sin(crs), d * math.cos(crs), ev.r1, ev.r2, ev.phi);
            n += 1;
            var r = regionFromValues(poly, ev.alt_low * FT2M, ev.alt_high * FT2M, rain, snow, "aw-" ~ n);
            # the pattern belongs to the volume: seeded from its own size and heights, not its place in the list
            if (r != nil) { r.seed = math.mod(int(ev.r1) + 3 * int(ev.r2) + 7 * int(ev.alt_high) + 11 * ev.geometry, 9973); append(out, r); }
        }
        return {regions: out, source: "Advanced Weather", note: size(out) ? sprintf("%d rain/snow volume%s in range", size(out), size(out) == 1 ? "" : "s")
                                                                          : "no rain or snow in range"};
    }
    var rain = getprop("/environment/rain-norm") or 0;
    var snow = getprop("/environment/snow-norm") or 0;
    if (rain <= 0 and snow <= 0) return {regions: [], source: "basic weather", note: "no rain or snow: clouds alone give no echo"};
    # rain falls from the surface to the top of the cloud layers that make it (broken or overcast, else the lowest)
    var top = nil; var lowest = nil;
    foreach (var l; props.globals.getNode("/environment/clouds", 1).getChildren("layer")) {
        var cov = l.getValue("coverage") or "clear";
        if (cov == "clear" or cov == "") continue;
        var t = ((l.getValue("elevation-ft") or 0) + (l.getValue("thickness-ft") or 0)) * FT2M;
        if (lowest == nil or t < lowest) lowest = t;
        if ((cov == "broken" or cov == "overcast") and (top == nil or t > top)) top = t;
    }
    if (top == nil) top = lowest;
    if (top == nil) top = 3000;                # rain with no layer reported: assume a 3 km rain column
    var big = maxRangeM * 2 + 50000;
    # rain patches fixed to the ground (a 0.5 degree grid point), so they don't travel with the aircraft
    var g = geo.Coord.new().set_latlon(math.round(ac.lat() * 2) / 2, math.round(ac.lon() * 2) / 2, 0);
    var gd = ac.distance_to(g); var gc = ac.course_to(g) * math.pi / 180;
    var r = regionFromValues([[big, -big], [big, big], [-big, big], [-big, -big]], -500, top, rain, snow, "metar",
                             [gd * math.sin(gc), gd * math.cos(gc)]);
    return {regions: r == nil ? [] : [r], source: "basic weather",
            note: sprintf("%s everywhere, %.0f dBZ, to %d ft", r.kind, r.dbz, top / FT2M)};
};

# Entry and exit (m along the ray) of a ray from the origin along (ue, un) through a convex polygon, or nil.
var rayChord = func(poly, ue, un) {
    var tE = -1e12; var tL = 1e12;
    var np = size(poly);
    for (var i = 0; i < np; i += 1) {
        var a = poly[i]; var b = poly[math.mod(i + 1, np)];
        var ex = b[0] - a[0]; var ey = b[1] - a[1];
        var nx = ey; var ny = -ex;                 # outward normal of a counter-clockwise edge
        var den = nx * ue + ny * un;
        var num = nx * (a[0]) + ny * (a[1]);        # n . (a - origin)
        if (math.abs(den) < 1e-12) { if (num < 0) return nil; continue; }
        var t = num / den;
        if (den < 0) { if (t > tE) tE = t; } else { if (t < tL) tL = t; }
        if (tE > tL) return nil;
    }
    if (tL <= 0) return nil;
    return [tE < 0 ? 0 : tE, tL];
};

# One azimuth cut through the live regions: same output as solver.nas scanAzimuth.
var BEAM_RAYS = [[-1.2, 0.412], [0.0, 1.0], [1.2, 0.412]];   # offset (deg), two-way weight
var scanLive = func(regions, cfg) {
    var az = math.mod(cfg.heading_deg + cfg.az_offset_deg, 360.0);
    var vtan = math.sin(cfg.vbw_deg / 2 * math.pi / 180) / math.cos(cfg.vbw_deg / 2 * math.pi / 180);
    var ttan = math.sin(cfg.tilt_deg * math.pi / 180) / math.cos(cfg.tilt_deg * math.pi / 180);
    var scale = cfg.hbw_deg / 3.0;
    var rays = [];
    foreach (var br; BEAM_RAYS) {
        var a = (az + br[0] * scale) * math.pi / 180;
        var ue = math.sin(a); var un = math.cos(a);
        var hits = [];
        forindex (var ri; regions) {
            var rg = regions[ri];
            var ch = rayChord(rg.poly, ue, un);
            if (ch != nil) append(hits, {rg: rg, ri: ri, entry: ch[0], exit: ch[1], pat: nil, pr: -1e9});
        }
        append(rays, {ue: ue, un: un, w: br[1], hits: hits, lastZ: 0, lastTop: nil});
    }
    var n = int(cfg.max_range_m / cfg.gate_m + 0.999);
    var gates = [];
    var beamAlt = func(rng) { return cfg.own_alt_m + rng * ttan + rng * rng / (2 * RE43); };
    var vfill = func(rg, rng) {                    # share of the beam's height inside the region (0..1)
        var c = beamAlt(rng); var hb = rng * vtan; if (hb < 1) hb = 1;
        var lo = c - hb; var hi = c + hb;
        var ov = (hi < rg.top ? hi : rg.top) - (lo > rg.base ? lo : rg.base);
        return ov <= 0 ? 0 : ov / (hi - lo);
    };
    var wsum = 0; foreach (var ry; rays) wsum += ry.w;
    var cum = 0;                                   # two-way attenuation (dB) up to this gate's start
    for (var i = 0; i < n; i += 1) {
        var start = i * cfg.gate_m;
        var end = start + cfg.gate_m; if (end > cfg.max_range_m) end = cfg.max_range_m;
        var centre = (start + end) * 0.5;
        var zsum = 0; var best = nil; var bestZ = 0; var attNow = 0;
        var vfs = {};                              # beam filling per region at this range, the same for all three rays
        forindex (var k; rays) {
            var ry = rays[k];
            # the side rays change slowly along the range (the beam blurs them anyway): work them out on every
            # other gate and keep the last answer in between
            if (k != 1 and math.mod(i, 2) == 1) {
                zsum += ry.w * ry.lastZ;
                if (ry.lastTop != nil and ry.w * ry.lastZ > bestZ) { bestZ = ry.w * ry.lastZ; best = ry.lastTop; }
                continue;
            }
            var x = centre * ry.ue; var y = centre * ry.un;
            var zr = 0; var top = nil;
            foreach (var h; ry.hits) {
                if (h.exit < start or h.entry > end) continue;
                var f = vfs[h.ri];
                if (f == nil) { f = vfill(h.rg, centre); vfs[h.ri] = f; }
                if (f <= 0) continue;
                # the patterns are 2 km and larger: look them up again only every 900 m along the ray
                if (centre - h.pr > 900) { h.pat = patterns(h.rg.seed, x - h.rg.anchor[0], y - h.rg.anchor[1]); h.pr = centre; }
                var e = localEcho(h.rg, rateShare(h.rg, x, y, h.pat), k == 1);
                if (e == nil) continue;
                var z = e[0] * f;
                if (z > zr) { zr = z; top = h.rg; }
                if (k == 1 and e[1] * f > attNow) attNow = e[1] * f;
            }
            zsum += ry.w * zr;
            ry.lastZ = zr; ry.lastTop = top;
            if (top != nil and ry.w * zr > bestZ) { bestZ = ry.w * zr; best = top; }
        }
        var half = 2 * attNow * (centre - start) / 1000;
        if (best != nil and zsum > 0) {
            var received = 10 * math.log10(zsum / wsum) - (cum + half);
            append(gates, received > 0 ? {dbz: received, hydro: best.kind, id: best.id, atten: cum + half,
                                          start: start, end: end, centre: centre} : nil);
        } else append(gates, nil);
        cum += 2 * attNow * (end - start) / 1000;
    }
    return gates;
};
