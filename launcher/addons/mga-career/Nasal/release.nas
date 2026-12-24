# mga-career: bug drop jobs. Sterile insect releases flown the way the real programs fly them: the
# Medfly Preventive Release Program over Los Angeles, Tampa Bay and Miami, and the New World screwworm
# dispersal on the south Texas border. GPL-2.0-or-later (fgfs-mga).
#
# Rules and sources: data/release-jobs.xml. A job is a square release block over the program's real
# area; take it within 60 nm (fly to the program's base first). Fly parallel lines the program's
# spacing apart (1/4 mile in Los Angeles and Texas, 1/6 mile in Florida) at its release altitude
# (Los Angeles 1,000-3,000 ft AGL, target 2,000; Florida 1,400-1,700 ft) with the release machine on
# (/controls/ag/release; auto-release, on by default, runs it inside the block at altitude). The
# machine meters the program's density (flies per square mile) out of a chilled box; a box holds
# 2.5 to 7 million flies; land and load another. No release when the air is below 0 C. 95% of the block
# covered finishes it and bills the whole block; Call off bills what's done. The lightbar's A/B and
# swath width can be set to the line spacing.

var relN = careerN.getNode("release", 1);
var RJ = nil;
var rel = nil;
var relTimer = nil;
var MI_M = 1609.344;

var relRules = func {
    if (RJ != nil) return RJ;
    careerN.removeChild("release-rules");
    var n = careerN.getNode("release-rules", 1);
    var own = exportDir() ~ "/release-jobs.xml";
    var e = [];
    var ok = io.stat(own) != nil ? call(func io.read_properties(own, n), [], nil, nil, e) : nil;
    if (ok == nil or size(e)) io.read_properties(basePath ~ "/data/release-jobs.xml", n);
    RJ = {programs: []};
    foreach (var k; ["pay-per-sq-mi", "done-fraction", "take-within-nm"]) RJ[k] = n.getValue(k);
    foreach (var p; n.getChildren("program")) {
        var h = {};
        foreach (var c; p.getChildren()) h[c.getName()] = c.getValue();
        append(RJ.programs, h);
    }
    return RJ;
};

var BLOCK_SQMI = [4, 9, 16, 25, 36, 64];
var releaseOffers = func {
    var R = relRules();
    var t = today();
    var week = int(t[3] / 7);
    var out = [];
    forindex (var i; R.programs) {
        var p = R.programs[i];
        var r = lcg(week * 89 + i * 7 + 3);
        var sq = BLOCK_SQMI[int(r[1] * size(BLOCK_SQMI))];
        append(out, {prog: p, sqmi: sq, pay: sq * R["pay-per-sq-mi"], flies: sq * p["per-sq-mi"]});
    }
    return out;
};
var nmFrom = func(lat, lon) { var p = geo.aircraft_position(); distM(p.lat(), p.lon(), lat, lon) / NM };

var showReleases = func {
    var o = releaseOffers();
    var lines = [];
    forindex (var i; o)
        append(lines, sprintf("%d. %s: %d sq mi block, %s, %.1f million flies, lines %s apart at %d ft AGL (%d nm away; base %s)",
            i + 1, o[i].prog.name, o[i].sqmi, usd(o[i].pay), o[i].flies / 1e6,
            o[i].prog["line-mi"] < 0.2 ? "1/6 mile" : "1/4 mile", o[i].prog["target-agl-ft"],
            nmFrom(o[i].prog.lat, o[i].prog.lon), o[i].prog.base));
    tell("Bug drop jobs this week (pay is an estimate): " ~ join("; ", lines) ~ ". Take one within 60 nm of its area.", 16);
    return o;
};

var setRelStatus = func {
    if (rel == nil) { relN.setValue("status", "no release job"); return; }
    var p = geo.aircraft_position();
    var b = bearingDeg(p.lat(), p.lon(), rel.f.lat, rel.f.lon);
    relN.setValue("status", sprintf("%s: %d%% of %d sq mi, %.2f million flies left in the box, block %.1f nm at %d o'clock",
        rel.o.prog.name, coverFrac(rel.cov) * 100, rel.o.sqmi, rel.box / 1e6, distM(p.lat(), p.lon(), rel.f.lat, rel.f.lon) / NM,
        clockOf(b, getprop("/orientation/heading-deg") or 0)));
    relN.setValue("coverage", coverFrac(rel.cov));
    relN.setValue("box-flies", rel.box);
};
var releaseStatus = func { setRelStatus(); tell(relN.getValue("status"), 10); };

# take the offer nearest you (or number i)
var takeRelease = func(i = -1) {
    if (!enabled()) { tell("Start your career first (Career menu)."); return; }
    if (rel != nil) { tell("You're on a release job: " ~ relN.getValue("status")); return; }
    var R = relRules();
    var o = releaseOffers();
    if (i < 0) {
        i = 0;
        forindex (var k; o) if (nmFrom(o[k].prog.lat, o[k].prog.lon) < nmFrom(o[i].prog.lat, o[i].prog.lon)) i = k;
    }
    var off = o[i];
    var lat = relN.getValue("test-lat") or off.prog.lat;
    var lon = relN.getValue("test-lon") or off.prog.lon;
    var d = nmFrom(lat, lon);
    if (d > R["take-within-nm"]) {
        tell(sprintf("The nearest release work is %s, %d nm away. Fly to %s, %s, and take it there.",
            off.prog.name, d, off.prog.base, off.prog["base-name"]), 10);
        return;
    }
    var side = math.sqrt(off.sqmi) * MI_M;
    var line = off.prog["line-mi"] * MI_M;
    var f = {lat: lat, lon: lon, hdg: relN.getValue("test-hdg") or 0, L: side, W: side, du: 200, dv: line / 4};
    rel = {o: off, f: f, cov: newCover(f), box: onGround() ? off.prog["box-flies"] : 0, released: 0, last: nil, model: nil,
           entered: 0, emptyTold: 0, coldTold: 0, line: line};
    var path = exportDir() ~ "/release-block.ac";
    var e = [];
    call(func { os.path.new(path).create_dir(); var fh = io.open(path, "w"); io.write(fh, fieldAc(f)); io.close(fh); }, [], nil, nil, e);
    var elev = geo.elevation(f.lat, f.lon);
    if (!size(e) and elev != nil) rel.model = geo.put_model(path, f.lat, f.lon, elev, f.hdg);
    setRelStatus();
    tell(sprintf("Release job: %s, a %d sq mi block (%.0f by %.0f mi, lines run north-south), %s. %d nm at %d o'clock. Fly lines %s apart at %d ft AGL (%d-%d), about %d kt. %s",
        off.prog.name, off.sqmi, side / MI_M, side / MI_M, usd(off.pay), d,
        clockOf(bearingDeg(geo.aircraft_position().lat(), geo.aircraft_position().lon(), f.lat, f.lon), getprop("/orientation/heading-deg") or 0),
        off.prog["line-mi"] < 0.2 ? "1/6 mile" : "1/4 mile", off.prog["target-agl-ft"], off.prog["agl-min-ft"], off.prog["agl-max-ft"], off.prog.kt,
        rel.box > 0 ? sprintf("Chilled box loaded: %.1f million flies.", rel.box / 1e6) : "Land and load a chilled box (Career > Load a release box)."), 16);
    if (relTimer == nil) relTimer = maketimer(0.5, func { var e = []; call(relTick, [], nil, nil, e); if (size(e)) logprint(LOG_ALERT, "mga-career: release: ", e[0], " at ", e[1], ":", e[2]); });
    relTimer.start();
    return rel;
};

var relSample = func(lat, lon, aglFt, airC) {
    if (rel == nil) return;
    var R = relRules(); var P = rel.o.prog;
    var uv = fieldUV(rel.f, lat, lon);
    var inside = inField(rel.f, uv);
    var band = aglFt >= P["agl-min-ft"] and aglFt <= P["agl-max-ft"];
    var warm = airC == nil or airC >= P["min-air-c"];
    if (inside and !warm and !rel.coldTold) { rel.coldTold = 1; tell("Air below 0 C: the program doesn't release in it (the flies won't fly)."); }
    if (setting("release/auto", 1)) setprop("/controls/ag/release", inside and band and warm and rel.box > 0 ? 1 : 0);
    if (inside and !rel.entered) { rel.entered = 1; tell("In the release block. Keep the lines evenly spaced."); }
    if (getprop("/controls/ag/release") and rel.box > 0 and rel.last != nil) {
        var du = uv[0] - rel.last[0]; var dv = uv[1] - rel.last[1];
        var d = math.sqrt(du * du + dv * dv);
        if (d < 1000) {
            var n = P["per-sq-mi"] * (d * rel.line) / (MI_M * MI_M);    # the machine meters density x line spacing
            rel.box = maxv(0, rel.box - n); rel.released += n;
            if (band) coverSwath(rel.f, rel.cov, rel.last, uv, rel.line);
        }
        if (rel.box <= 0) {
            setprop("/controls/ag/release", 0);
            if (!rel.emptyTold) { rel.emptyTold = 1; tell(sprintf("Release box empty at %d%%: land and load another (Career > Load a release box).", coverFrac(rel.cov) * 100), 10); }
        }
    }
    rel.last = uv;
    if (coverFrac(rel.cov) >= R["done-fraction"]) finishRelease(1);
};
var relTick = func {
    if (rel == nil) { relTimer.stop(); return; }
    relSample(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), getprop("/position/altitude-agl-ft") or 0,
              getprop("/environment/temperature-degc"));
    if (rel != nil) { var t = getprop("/sim/time/elapsed-sec") or 0; if (t - (rel["st"] or 0) > 2) { rel.st = t; setRelStatus(); } }
};
var loadReleaseBox = func {
    if (rel == nil) { tell("No release job on."); return; }
    if (!onGround() or (getprop("/velocities/groundspeed-kt") or 0) > 2) { tell("Stop on the ground to load a box."); return; }
    rel.box = rel.o.prog["box-flies"]; rel.emptyTold = 0; setRelStatus();
    tell(sprintf("Chilled box loaded: %.1f million flies (kept at 38 F or below until release).", rel.box / 1e6), 6);
};
var finishRelease = func(full) {
    if (rel == nil) return;
    var r = rel; rel = nil;
    if (r.model != nil) r.model.remove();
    setprop("/controls/ag/release", 0);
    relN.setValue("status", "no release job");
    var frac = coverFrac(r.cov);
    var sq = full ? r.o.sqmi : int(r.o.sqmi * frac * 10) / 10;
    var c = int(sq * relRules()["pay-per-sq-mi"] * 100 + 0.5);
    relN.setValue("last-sq-mi", sq);
    if (c <= 0) { tell("Release job called off: nothing released in the block, nothing billed.", 6); return; }
    post("job", c, sprintf("%s: %s sq mi, %.2f million flies", r.o.prog.name, sq, r.released / 1e6),
         {job: r.o.prog.id, sq_mi_billed: sq, block_sq_mi: r.o.sqmi, coverage: int(frac * 1000) / 1000,
          flies_released: int(r.released), rate_per_sq_mi: relRules()["pay-per-sq-mi"]});
    tell(sprintf("%s %s: billed %s sq mi, %s. Balance %s", r.o.prog.name, full ? "done" : "called off", sq, money(c), money(balance())), 10);
};
var callOffRelease = func { if (rel == nil) tell("No release job on."); else finishRelease(0); };
