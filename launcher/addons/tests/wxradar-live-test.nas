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
var first = nil; var last = nil; var peak = nil;
forindex (var i; g) if (g[i] != nil) { if (first == nil) first = i; last = i; if (peak == nil or g[i].dbz > g[peak].dbz) peak = i; }
var gm = cfg(0).gate_m;
yes("echo starts inside the storm, not before its near edge", first * gm >= 27000 - gm and first * gm < 29500);
yes("echo ends inside the storm, not past its far edge", (last + 1) * gm <= 33000 + gm and (last + 1) * gm > 30500);
yes("storm core strong (40+ dBZ)", g[peak].dbz > 40);
yes("storm edge weaker than its core by 10 dB or more", g[first].dbz < g[peak].dbz - 10 and g[last].dbz < g[peak].dbz - 10);
yes("40 deg off the nose: nothing", scanLive([storm], cfg(40))[peak] == nil);
# attenuation builds up through the storm, two ways
var mono = 1; for (var i = first + 1; i <= last; i += 1) if (g[i].atten < g[i - 1].atten - 1e-9) mono = 0;
yes("attenuation only grows through the storm", mono);
yes("two-way attenuation across a 50 mm/h core is over 5 dB", g[last].atten > 5);
# a storm behind the first one is shaded
var storm2 = regionFromValues(shapePoly(1, 0, 50000, 3000, 3000, 0), 0, 6000, 1.0, -1, "s2");
var g2 = scanLive([storm, storm2], cfg(0));
var g2alone = scanLive([storm2], cfg(0));
var gi = int(50000 / cfg(0).gate_m);
# by the two-way loss through the first storm's rain (about 5 dB through its 50 mm/h core)
yes("storm behind a storm reads weaker by the loss through the first",
    g2[gi] != nil and g2alone[gi].dbz - g2[gi].dbz > 3
    and math.abs(g2alone[gi].dbz - g2[gi].dbz - (g2[gi].atten - g2alone[gi].atten)) < 0.01);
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

# inside a rain layer (Advanced Weather's 32 km square): faded edge, round corners, patches, nothing outside
var lay = regionFromValues(shapePoly(3, 0, 0, 16000, 16000, 0), 0, 2000, 2 / 3, -1, "layer");
near("layer fade width (m)", lay.w, 4800, 1);
yes("nothing outside the volume", rateShare(lay, 16100, 0) == 0 and rateShare(lay, 0, -16100) == 0);
yes("nothing right at the edge", rateShare(lay, 15990, 0) == 0);
yes("corner rounded: depth on the diagonal less than the plain distance", depthIn(lay, 13000, 13000) < 3000 - 100);
yes("no rounding along an edge's middle", math.abs(depthIn(lay, 13000, 0) - 3000) < 1);
var wide = regionFromValues(shapePoly(3, 0, 0, 100000, 100000, 0), 0, 2000, 2 / 3, -1, "wide");
var tot = 0; var cnt = 0; var lo = 99; var hi = 0;
for (var x = -90000; x <= 90000; x += 1500) for (var y = -90000; y <= 90000; y += 1500) {
    var f = rateShare(wide, x, y); tot += f; cnt += 1; if (f < lo) lo = f; if (f > hi) hi = f;
}
near("patches average FlightGear's rate away from the edge", tot / cnt, 1.0, 0.2);
yes("patches vary at least 2 times across the layer", hi > 2 * lo);
yes("no patch over 1.6 times FlightGear's rate", hi <= 1.6 + 1e-9);
yes("same point, same answer", rateShare(lay, 1234, -987) == rateShare(lay, 1234, -987));
# the pattern belongs to the volume: move the volume 5 km east, the pattern moves with it
var lay2 = regionFromValues(shapePoly(3, 5000, 0, 16000, 16000, 0), 0, 2000, 2 / 3, -1, "layer");
near("pattern moves with the volume", rateShare(lay2, 6234, -987), rateShare(lay, 1234, -987), 1e-9);
var gl1 = scanLive([lay], cfg(0));
var n1 = 0; foreach (var gg; gl1) if (gg != nil) n1 += 1;
yes("layer seen inside and nothing past its far edge", gl1[int(9000 / cfg(0).gate_m)] != nil and gl1[int(17000 / cfg(0).gate_m)] == nil);
# beam width: a small shower 2 deg off the beam's centre still shows, at 8 deg it doesn't
var sh = regionFromValues(shapePoly(1, 0, 60000, 1500, 1500, 0), 0, 6000, 1.0, -1, "sh");
var gi2 = int(60000 / cfg(0).gate_m);
yes("shower 2 deg off the beam's centre shows (beam is 3 deg wide)", scanLive([sh], cfg(2))[gi2] != nil);
yes("shower 8 deg off: nothing", scanLive([sh], cfg(8))[gi2] == nil);
yes("off centre reads weaker than on centre", scanLive([sh], cfg(2))[gi2].dbz < scanLive([sh], cfg(0))[gi2].dbz);

print("wxradar-live-test: ", checks, " checks, ", fails, " failed");
if (fails) die("wxradar-live-test failed");
