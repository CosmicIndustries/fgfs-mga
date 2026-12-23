# Unit tests for mga-wxradar/Nasal/live.nas (the radar's live-weather solver). Run with nasal-run:
#   nasal-run nasal-fg-prelude.nas ../mga-wxradar/Nasal/live.nas wxradar-live-test.nas
# GPL-2.0-or-later.
var fails = 0; var checks = 0;
var near = func(name, got, want, tol) {
    checks += 1;
    if (got == nil or math.abs(got - want) > tol) { fails += 1; print("FAIL ", name, ": got ", got == nil ? "nil" : got, ", want ", want, " +/- ", tol); }
};
var yes = func(name, c) { checks += 1; if (!c) { fails += 1; print("FAIL ", name); } };

# rain rates at the NWS class boundaries, and FlightGear's METAR classes
near("rate light/moderate boundary", rateFor(1 / 3, RAIN_ANCHORS), 2.5, 0.001);
near("rate moderate/heavy boundary", rateFor(2 / 3, RAIN_ANCHORS), 7.6, 0.001);
near("rate at 1.0", rateFor(1.0, RAIN_ANCHORS), 50, 0.001);
near("METAR class 2 = moderate top", rateFor(2, RAIN_ANCHORS), 7.6, 0.001);
near("METAR class 3 = 1.0", rateFor(3, RAIN_ANCHORS), 50, 0.001);
near("no rain", rateFor(0, RAIN_ANCHORS), 0, 0);
# Marshall-Palmer
near("dBZ 50 mm/h", dbzRain(50), 50.17, 0.05);
near("dBZ 2.5 mm/h", dbzRain(2.5), 29.38, 0.05);
near("dBZ 7.6 mm/h", dbzRain(7.6), 37.10, 0.05);
# ITU-R P.838-3 10 GHz
near("attenuation 10 mm/h", attenFor(10), 0.01217 * math.pow(10, 1.2571), 1e-6);

# a convex square 2 km wide, 5 to 7 km north
var sq = [[1000, 5000], [1000, 7000], [-1000, 7000], [-1000, 5000]];
var ch = rayChord(sq, 0, 1);
near("chord entry", ch[0], 5000, 0.01); near("chord exit", ch[1], 7000, 0.01);
yes("ray east misses", rayChord(sq, 1, 0) == nil);
yes("ray south misses", rayChord(sq, 0, -1) == nil);
var inside = [[1000, -1000], [1000, 1000], [-1000, 1000], [-1000, -1000]];
var ci = rayChord(inside, 0, 1);
near("inside: entry 0", ci[0], 0, 0.01); near("inside: exit", ci[1], 1000, 0.01);

# shapes match Advanced Weather's own inside tests (local_weather.nas effect_volume_loop)
var awInside = func(geom, px, py, r1, r2, phiDeg) {
    var phi = phiDeg * math.pi / 180;
    var x = px * math.cos(phi) - py * math.sin(phi);
    var y = py * math.cos(phi) + px * math.sin(phi);
    if (geom == 2) return x * x / (r1 * r1) + y * y / (r2 * r2) < 1;
    return x > -r1 and x < r1 and y > -r2 and y < r2;
};
var polyInside = func(poly, px, py) {
    var np = size(poly);
    for (var i = 0; i < np; i += 1) {
        var a = poly[i]; var b = poly[math.mod(i + 1, np)];
        if ((b[0] - a[0]) * (py - a[1]) - (b[1] - a[1]) * (px - a[0]) < 0) return 0;
    }
    return 1;
};
foreach (var phi; [0, 30, 90, 135]) {
    var rect = shapePoly(3, 0, 0, 5000, 1000, phi);
    var agree = 1;
    for (var k = 0; k < 200; k += 1) {
        var px = (math.mod(k * 7919, 200) - 100) * 70; var py = (math.mod(k * 104729, 200) - 100) * 70;
        if (polyInside(rect, px, py) != (awInside(3, px, py, 5000, 1000, phi) ? 1 : 0)) agree = 0;
    }
    yes("rectangle phi " ~ phi ~ " matches Advanced Weather", agree);
}

var cfg = func(az) { return {own_alt_m: 1500, heading_deg: 0, az_offset_deg: az, tilt_deg: 0,
                             max_range_m: 40 * 1852, gate_m: 40 * 1852 / 120, hbw_deg: 3.0, vbw_deg: 3.0}; };
# one 50 dBZ column, 3 km radius, 30 km north, surface to 6 km
var storm = regionFromValues(shapePoly(1, 0, 30000, 3000, 3000, 0), 0, 6000, 1.0, -1, "s");
near("storm dBZ", storm.dbz, 50.17, 0.05);
var g = scanLive([storm], cfg(0));
var first = nil; var last = nil;
forindex (var i; g) if (g[i] != nil) { if (first == nil) first = i; last = i; }
near("echo starts at the storm's near edge (km)", first * cfg(0).gate_m / 1000, 27, 0.7);
near("echo ends at its far edge (km)", (last + 1) * cfg(0).gate_m / 1000, 33, 0.7);
yes("echo strong (40+ dBZ)", g[first + 2].dbz > 40);
yes("40 deg off the nose: nothing", scanLive([storm], cfg(40))[first + 2] == nil);
# attenuation: the far edge reads weaker than the near edge by the two-way path
near("two-way attenuation across the storm (dB)", g[last].atten - g[first].atten,
     2 * attenFor(50) * (((g[last].centre < 33000 ? g[last].centre : 33000) - 27000) - (g[first].centre > 27000 ? g[first].centre - 27000 : 0)) / 1000, 0.01);
near("received dBZ falls by the attenuation", g[first].dbz - g[last].dbz, g[last].atten - g[first].atten, 0.01);
# a storm behind the first one is shaded
var storm2 = regionFromValues(shapePoly(1, 0, 50000, 3000, 3000, 0), 0, 6000, 1.0, -1, "s2");
var g2 = scanLive([storm, storm2], cfg(0));
var g2alone = scanLive([storm2], cfg(0));
var gi = int(50000 / cfg(0).gate_m);
yes("storm behind a storm reads weaker", g2[gi] == nil or g2[gi].dbz < g2alone[gi].dbz - 10);
# beam filling and the earth's curve: a low shower far away is overshot with the antenna tilted up
var low = regionFromValues(shapePoly(1, 0, 70000, 3000, 3000, 0), 0, 600, 0.5, -1, "low");
var up = cfg(0); up.tilt_deg = 3;
var gl = scanLive([low], up);
yes("low shower at 38 NM overshot with 3 deg up tilt", gl[int(70000 / up.gate_m)] == nil);
var flat = cfg(0); flat.own_alt_m = 300;
var gf = scanLive([low], flat);
yes("same shower seen from 300 m with level tilt", gf[int(70000 / flat.gate_m)] != nil);
# rain everywhere (basic weather) fades with range
var big = 400000;
var every = regionFromValues([[big, -big], [big, big], [-big, big], [-big, -big]], -500, 3000, 2 / 3, -1, "metar");
var ge = scanLive([every], cfg(0));
yes("rain everywhere: near gate echo", ge[3] != nil);
yes("rain everywhere: weaker far out", ge[110] == nil or ge[110].dbz < ge[3].dbz - 5);

print("wxradar-live-test: ", checks, " checks, ", fails, " failed");
if (fails) die("wxradar-live-test failed");
