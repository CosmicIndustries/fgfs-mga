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
var regionFromValues = func(poly, baseM, topM, rain, snow, id) {
    var rr = rateFor(rain, RAIN_ANCHORS);
    var sr = rateFor(snow, SNOW_ANCHORS);
    if (rr <= 0 and sr <= 0) return nil;
    var dz = rr > 0 ? dbzRain(rr) : -99;
    var ds = sr > 0 ? dbzSnow(sr) : -99;
    return {poly: poly, base: baseM, top: topM, dbz: dz > ds ? dz : ds, atten: attenFor(rr) + attenFor(sr) * 0.1,
            kind: dz >= ds ? "rain" : "snow", id: id, rate: rr > 0 ? rr : sr};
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
            if (r != nil) append(out, r);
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
    var r = regionFromValues([[big, -big], [big, big], [-big, big], [-big, -big]], -500, top, rain, snow, "metar");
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

# bearings (deg, -180..180 relative to az) of a polygon's corners as seen from the aircraft: [min, max], or nil
# when the aircraft is inside it (every bearing).
var angularSpan = func(poly, azDeg) {
    var lo = 999; var hi = -999;
    foreach (var p; poly) {
        var b = math.atan2(p[0], p[1]) * 180 / math.pi - azDeg;
        while (b > 180) b -= 360;
        while (b <= -180) b += 360;
        if (b < lo) lo = b;
        if (b > hi) hi = b;
    }
    if (hi - lo > 180) return nil;
    return [lo, hi];
};

# One azimuth cut through the live regions: same output as solver.nas scanAzimuth.
var scanLive = func(regions, cfg) {
    var az = math.mod(cfg.heading_deg + cfg.az_offset_deg, 360.0);
    var ue = math.sin(az * math.pi / 180); var un = math.cos(az * math.pi / 180);
    var half = cfg.hbw_deg / 2;
    var vtan = math.sin(cfg.vbw_deg / 2 * math.pi / 180) / math.cos(cfg.vbw_deg / 2 * math.pi / 180);
    var ttan = math.sin(cfg.tilt_deg * math.pi / 180) / math.cos(cfg.tilt_deg * math.pi / 180);
    # chords along this radial; a region the beam's edge touches but the centre misses counts at its nearest bearing
    var hits = [];
    foreach (var rg; regions) {
        var ch = rayChord(rg.poly, ue, un);
        if (ch == nil) {
            var sp = angularSpan(rg.poly, az);
            if (sp == nil) continue;
            var edge = nil;
            if (sp[0] > 0 and sp[0] <= half) edge = sp[0] + 0.01;
            elsif (sp[1] < 0 and sp[1] >= -half) edge = sp[1] - 0.01;
            if (edge == nil) continue;
            var a2 = (az + edge) * math.pi / 180;
            ch = rayChord(rg.poly, math.sin(a2), math.cos(a2));
            if (ch == nil) continue;
        }
        append(hits, {rg: rg, entry: ch[0], exit: ch[1]});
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
    for (var i = 0; i < n; i += 1) {
        var start = i * cfg.gate_m;
        var end = start + cfg.gate_m; if (end > cfg.max_range_m) end = cfg.max_range_m;
        var centre = (start + end) * 0.5;
        var best = nil;
        foreach (var h; hits) {
            if (h.exit < start or h.entry > end) continue;
            var f = vfill(h.rg, centre);
            if (f <= 0) continue;
            var atten = 0;
            foreach (var p; hits) {
                var a = p.entry; var b = p.exit < centre ? p.exit : centre;
                if (b <= a) continue;
                if (vfill(p.rg, (a + b) * 0.5) <= 0) continue;
                atten += 2 * p.rg.atten * (b - a) / 1000;
            }
            var received = h.rg.dbz - atten + 10 * math.log10(f);
            if (best == nil or received > best.dbz)
                best = {dbz: received, hydro: h.rg.kind, id: h.rg.id, atten: atten, start: start, end: end, centre: centre};
        }
        append(gates, (best != nil and best.dbz > 0) ? best : nil);
    }
    return gates;
};
