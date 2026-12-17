# mga-wxradar: synthetic airborne weather-radar beam solver (fgfs-mga, GPL-2.0-or-later), 2026-12-17.
#
# A line-by-line Nasal port of aircraft/weather/radar.py (scan_azimuth), so the cockpit display and the
# Python training reference give the same returns for the same cells. Local frame: east/north metres from the
# aircraft, altitudes metres MSL. Cells are vertical cylinders an instructor sets up; nothing here reads
# FlightGear's cloud layers or rain-norm as radar reflectivity.
# Not modelled (same as the reference): ground clutter, refraction, antenna stabilisation, side lobes, Doppler.

var DEG = math.pi / 180.0;
var tanDeg = func(d) { return math.sin(d * DEG) / math.cos(d * DEG); };
var ceil = func(x) { var f = int(x); return (x > f) ? f + 1 : f; };
var fmax = func(a, b) { return a > b ? a : b; };
var fmin = func(a, b) { return a < b ? a : b; };

# cfg: {own_alt_m, heading_deg, az_offset_deg, tilt_deg, max_range_m, gate_m, hbw_deg, vbw_deg}
var beamGeometry = func(cfg) {
    var az = math.mod(cfg.heading_deg + cfg.az_offset_deg, 360.0) * DEG;
    return [math.sin(az), math.cos(az), tanDeg(cfg.hbw_deg / 2.0), tanDeg(cfg.vbw_deg / 2.0)];
};

# Along-beam entry, exit and cross-track offset for a circular cell widened by margin_m, or nil.
var cellChord = func(cell, ue, un, margin_m) {
    var cross = cell.east * un - cell.north * ue;
    var r = cell.radius + margin_m;
    if (math.abs(cross) >= r) return nil;
    var along = cell.east * ue + cell.north * un;
    var half = math.sqrt(fmax(0.0, r * r - cross * cross));
    var entry = along - half;
    var exit = along + half;
    if (exit <= 0.0) return nil;
    return [fmax(0.0, entry), exit, cross];
};

var verticalIntersects = func(cell, range_m, cfg, vtan) {
    var centre = cfg.own_alt_m + range_m * tanDeg(cfg.tilt_deg);
    var half = fmax(1.0, range_m * vtan);
    return (centre + half >= cell.base) and (centre - half <= cell.top);
};

var pathLengthBefore = func(cell, range_m, ue, un, cfg, vtan) {
    var chord = cellChord(cell, ue, un, 0.0);
    if (chord == nil) return 0.0;
    var start = fmax(0.0, chord[0]);
    var end = fmin(range_m, chord[1]);
    if (end <= start) return 0.0;
    if (!verticalIntersects(cell, (start + end) * 0.5, cfg, vtan)) return 0.0;
    return end - start;
};

# One azimuth cut. Returns a vector with one entry per range gate: nil, or
# {dbz, hydro, id, atten, start, end, centre}. The strongest received return in a gate wins; attenuation is
# integrated through every cell before the gate, both ways.
var scanAzimuth = func(cells, cfg) {
    var g = beamGeometry(cfg);
    var ue = g[0]; var un = g[1]; var htan = g[2]; var vtan = g[3];
    var n = ceil(cfg.max_range_m / cfg.gate_m);
    var gates = [];
    for (var i = 0; i < n; i += 1) {
        var start = i * cfg.gate_m;
        var end = fmin(cfg.max_range_m, start + cfg.gate_m);
        var centre = (start + end) * 0.5;
        var beam_r = fmax(1.0, centre * htan);
        var best = nil;
        foreach (var cell; cells) {
            var chord = cellChord(cell, ue, un, beam_r);
            if (chord == nil) continue;
            if (chord[1] < start or chord[0] > end) continue;
            if (fmax(0.0, math.abs(chord[2]) - cell.radius) > beam_r) continue;
            var sample = fmin(fmax(centre, chord[0]), chord[1]);
            if (!verticalIntersects(cell, sample, cfg, vtan)) continue;
            var atten = 0.0;
            foreach (var pc; cells)
                atten += 2.0 * pc.atten * pathLengthBefore(pc, centre, ue, un, cfg, vtan) / 1000.0;
            var received = cell.dbz - atten;
            if (best == nil or received > best.dbz)
                best = {dbz: received, hydro: cell.hydro, id: cell.id, atten: atten, start: start, end: end, centre: centre};
        }
        append(gates, (best != nil and best.dbz > 0.0) ? best : nil);
    }
    return gates;
};

# Colour level of a received dBZ, the same breaks as aircraft/weather/render_ppi.py:
# 0 below 20, 1 below 30, 2 below 40, 3 at 40 and above.
var level = func(dbz) {
    if (dbz < 20.0) return 0;
    if (dbz < 30.0) return 1;
    if (dbz < 40.0) return 2;
    return 3;
};
