# mga-career: ag jobs. Spray and seeding work on real south Georgia seasons, paid at real aerial custom
# rates, with weekly demand that follows real world crop prices. GPL-2.0-or-later (fgfs-mga).
#
# Rules and sources: data/ag-jobs.xml. Prices: FRED's CSV of the IMF world price series for maize,
# soybeans, cotton, wheat and groundnuts, fetched at most once a day into Export (a saved copy in
# data/crop-prices.csv when FRED can't be reached; the job board says which). The farm programs
# (crop insurance, ARC/PLC, EQIP cost-share) pay the farmer, not the pilot: they show up here as the
# fall cover crop seeding work (EQIP practice 340) and in the In-game Revenue Service as the Form 4136
# fuel credit on fuel burned for farm work, which the applicator claims when the farmer waives it.
#
# A job puts a field (orange boundary) on open land 2-6 nm away. Fly passes over it at application
# height (spray 20 ft AGL or lower, seed 40 ft) with the boom on (/controls/ag/spray; auto-boom opens
# it over the field at height, like the flow controllers ag GPS units carry). The lightbar's swath
# width (/sim/mga-lightbar/swath-width-ft) sets the swath. The hopper empties at the job's gallons per
# acre; land and reload. 95% covered finishes the job and bills the whole field; Call off bills what's
# done. Pay is a "job" line in the ledger with the fuel burned.

var agN = careerN.getNode("ag", 1);
var A = nil;           # rules
var prices = nil;      # {table, source, month}
var job = nil;
var agTimer = nil;

var agRules = func {
    if (A != nil) return A;
    careerN.removeChild("ag-rules");
    var n = careerN.getNode("ag-rules", 1);
    var own = exportDir() ~ "/ag-jobs.xml";
    var e = [];
    var ok = io.stat(own) != nil ? call(func io.read_properties(own, n), [], nil, nil, e) : nil;
    var src = own;
    if (ok == nil or size(e)) { io.read_properties(basePath ~ "/data/ag-jobs.xml", n); src = "the add-on's data/ag-jobs.xml"; }
    A = {source: src, jobs: [], hoppers: {}};
    foreach (var k; ["aerial-spray-rate", "aerial-seed-rate", "price-months", "price-url", "spray-max-agl-ft",
                     "seed-max-agl-ft", "done-fraction"]) A[k] = n.getValue(k);
    foreach (var j; n.getChildren("job")) {
        var h = {};
        foreach (var c; j.getChildren()) h[c.getName()] = c.getValue();
        append(A.jobs, h);
    }
    foreach (var h; n.getChildren("hopper")) A.hoppers[h.getValue("id")] = h.getValue("gal");
    return A;
};

var pricePath = func exportDir() ~ "/crop-prices.csv";
var loadPrices = func {
    var path = pricePath(); var src = "FRED (live copy)";
    if (io.stat(path) == nil) { path = basePath ~ "/data/crop-prices.csv"; src = "the saved copy (FRED not reached yet)"; }
    var e = [];
    var t = call(func io.readfile(path), [], nil, nil, e);
    if (size(e) or t == nil) { prices = nil; return; }
    var tbl = priceTable(t);
    prices = {table: tbl, source: src, month: size(tbl.months) ? tbl.months[size(tbl.months) - 1] : "?"};
};
# fetch once a day, if FRED answers; the old copy (or the saved one) stays until a fetch works
var fetchPrices = func {
    var path = pricePath();
    var st = io.stat(path);
    if (st != nil and systime() - st[9] < 20 * 3600) return;
    if (!contains(globals, "http")) return;
    var tmp = exportDir() ~ "/crop-prices.part";
    var e = [];
    call(func {
        os.path.new(exportDir() ~ "/x").create_dir();
        http.save(agRules()["price-url"], tmp)
            .done(func {
                var t = io.readfile(tmp);
                var tbl = priceTable(t);
                if (size(tbl.months) > 12 and contains(tbl, "PGNUTSUSDM")) {
                    var fh = io.open(path, "w"); io.write(fh, t); io.close(fh);
                    loadPrices();
                    logprint(LOG_INFO, "mga-career: crop prices from FRED through ", prices.month);
                } else logprint(LOG_ALERT, "mga-career: FRED's answer wasn't the crop price table; kept ", prices == nil ? "nothing" : prices.source);
            })
            .fail(func(r) { logprint(LOG_INFO, "mga-career: FRED not reached (", r.status or "?", "); crop prices from ", prices == nil ? "nothing" : prices.source); });
    }, [], nil, nil, e);
    if (size(e)) logprint(LOG_INFO, "mga-career: crop price fetch not started: ", e[0]);
};

var MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
var inSeason = func(j, m) { j.from <= j.to ? (m >= j.from and m <= j.to) : (m >= j.from or m <= j.to) };
var rateOf = func(j) { j.kind == "seed" ? agRules()["aerial-seed-rate"] : agRules()["aerial-spray-rate"] };
var ACRES = [80, 120, 160, 240, 320];

# This week's offers: every job in season, base x price factor of them, sizes from a stream that
# stays the same all week.
var offers = func {
    var R = agRules();
    if (prices == nil) loadPrices();
    var t = today();
    var week = int(t[3] / 7);
    var out = [];
    forindex (var ji; R.jobs) {
        var j = R.jobs[ji];
        if (!inSeason(j, t[1])) continue;
        var pf = prices == nil ? nil : priceFactor(prices.table, j.series, R["price-months"]);
        var f = pf == nil ? 1 : pf.factor;
        var n = int(j.base * f + 0.5);
        var r = lcg(week * 97 + ji * 13 + 1);
        for (var k = 0; k < n; k += 1) {
            r = lcg(r[0]);
            var acres = ACRES[int(r[1] * size(ACRES))];
            append(out, {job: j, acres: acres, pay: acres * rateOf(j), pf: pf, n: k});
        }
    }
    return sort(out, func(a, b) b.pay - a.pay);
};

var pfText = func(pf) {
    if (pf == nil) return "no price data";
    var d = (pf.now / pf.avg - 1) * 100;
    var mo = intOf(substr(pf.month, 5, 2));
    var when = (mo != nil and mo >= 1 and mo <= 12 ? substr(MONTHS[mo - 1], 0, 3) ~ " " : "") ~ substr(pf.month, 0, 4);
    return sprintf("%s world price %d%% %s its 5-year average", when, math.abs(d) + 0.5, d >= 0 ? "above" : "below");
};
var showOffers = func {
    var o = offers();
    var t = today();
    if (!size(o)) {
        tell(sprintf("No ag jobs in %s: south Georgia's spray and seeding season runs March to November.", MONTHS[t[1] - 1]), 10);
        return o;
    }
    var lines = [];
    for (var i = 0; i < size(o) and i < 5; i += 1)
        append(lines, sprintf("%d. %s, %d acres, %s (%s)", i + 1, o[i].job.name, o[i].acres, usd(o[i].pay),
               o[i].job.crop ~ " " ~ pfText(o[i].pf)));
    tell(sprintf("Ag jobs this week (%d; prices from %s): %s. Career > Take an ag job takes the first.",
         size(o), prices == nil ? "nowhere" : prices.source, join("; ", lines)), 16);
    return o;
};

var hopperCap = func {
    var t = agN.getValue("test-hopper-gal");
    if (t != nil and t > 0) return t;
    var id = getprop("/sim/aircraft") or "";
    foreach (var k; keys(agRules().hoppers)) if (id == k or find(k, id) == 0) return agRules().hoppers[k];
    return 0;
};
var turbine = func getprop("/engines/engine[0]/n1") != nil or getprop("/engines/engine[0]/n2") != nil;
var onGround = func {
    var w = getprop("/gear/gear[0]/wow") or getprop("/gear/gear[1]/wow");
    return w or (getprop("/position/altitude-agl-ft") or 99) < 3;
};

var fieldAc = func(f) {
    var hl = f.L / 2; var hw = f.W / 2; var b = 4; var y = 0.4;
    var q = [[-hl, -hw, hl, -hw + b], [-hl, hw - b, hl, hw], [-hl, -hw, -hl + b, hw], [hl - b, -hw, hl, hw]];
    var s = "AC3Db\nMATERIAL \"edge\" rgb 1 0.45 0  amb 1 0.45 0  emis 0.6 0.25 0  spec 0 0 0  shi 0  trans 0\n";
    s ~= "OBJECT world\nkids 1\nOBJECT poly\nname \"field-edge\"\nnumvert 16\n";
    foreach (var r; q) s ~= sprintf("%.2f %.2f %.2f\n%.2f %.2f %.2f\n%.2f %.2f %.2f\n%.2f %.2f %.2f\n",
                                    r[0], y, r[1], r[2], y, r[1], r[2], y, r[3], r[0], y, r[3]);
    s ~= "numsurf 4\n";
    for (var i = 0; i < 4; i += 1) s ~= sprintf("SURF 0x30\nmat 0\nrefs 4\n%d 0 0\n%d 0 0\n%d 0 0\n%d 0 0\n", 4 * i + 3, 4 * i + 2, 4 * i + 1, 4 * i);
    return s ~ "kids 0\n";
};

# Open land for the field, 2-6 nm away: crop or grass first, any solid ground after 40 tries.
var pickField = func(acres) {
    var sz = fieldSize(acres);
    var tl = agN.getValue("test-lat");
    if (tl != nil) return {lat: tl, lon: agN.getValue("test-lon"), hdg: agN.getValue("test-hdg") or 0, L: sz[0], W: sz[1]};
    var lat0 = getprop("/position/latitude-deg"); var lon0 = getprop("/position/longitude-deg");
    var any = nil;
    for (var i = 0; i < 60; i += 1) {
        var p = moveLatLon(lat0, lon0, rand() * 360, (2 + rand() * 4) * NM);
        var f = {lat: p[0], lon: p[1], hdg: int(rand() * 36) * 5, L: sz[0], W: sz[1]};
        var g = groundAt(f.lat, f.lon);
        if (g == nil or !g.solid or g.paved) continue;
        var ok = 1;
        foreach (var c; [[1, 1], [1, -1], [-1, 1], [-1, -1]]) {
            var cc = fieldCorner(f, c[0], c[1]);
            var gc = groundAt(cc[0], cc[1]);
            if (gc == nil or !gc.solid) { ok = 0; break; }
        }
        if (!ok) continue;
        var nm = lc(g.name);
        if (find("crop", nm) >= 0 or find("grass", nm) >= 0 or find("farm", nm) >= 0) return f;
        if (any == nil and i >= 0) any = f;
        if (i >= 40 and any != nil) return any;
    }
    return any;
};

var setStatus = func {
    if (job == nil) { agN.setValue("status", "no ag job"); return; }
    var p = geo.aircraft_position();
    var d = distM(p.lat(), p.lon(), job.f.lat, job.f.lon);
    var b = bearingDeg(p.lat(), p.lon(), job.f.lat, job.f.lon);
    agN.setValue("status", sprintf("%s, %d acres: %d%% covered, hopper %d of %d gal, field %.1f nm at %d o'clock",
        job.o.job.name, job.o.acres, coverFrac(job.cov) * 100, job.hopper, job.cap, d / NM, clockOf(b, getprop("/orientation/heading-deg") or 0)));
    agN.setValue("coverage", coverFrac(job.cov));
    agN.setValue("hopper-gal", job.hopper);
};
var agStatus = func { setStatus(); tell(agN.getValue("status"), 10); };

var takeJob = func(i = 0) {
    if (!enabled()) { tell("Start your career first (Career menu)."); return; }
    if (job != nil) { tell("You're on an ag job: " ~ agN.getValue("status")); return; }
    var cap = hopperCap();
    if (cap <= 0) { tell("Ag jobs need an ag aircraft with a hopper: AT-502B, AT-802, Ag-Cat, Dromader or An-2."); return; }
    var o = offers();
    if (!size(o)) { showOffers(); return; }
    if (i >= size(o)) i = 0;
    var f = pickField(o[i].acres);
    if (f == nil) { tell("No open land for a field near here. Try from another airport."); return; }
    job = {o: o[i], f: f, cov: newCover(f), cap: cap, hopper: onGround() ? cap : 0, last: nil, entered: 0,
           fuel: getprop("/consumables/fuel/total-fuel-gal"), fuelUsed: 0, model: nil, emptyTold: 0};
    var path = exportDir() ~ "/ag-field.ac";
    var e = [];
    call(func { os.path.new(path).create_dir(); var fh = io.open(path, "w"); io.write(fh, fieldAc(f)); io.close(fh); }, [], nil, nil, e);
    var elev = geo.elevation(f.lat, f.lon);
    if (!size(e) and elev != nil) job.model = geo.put_model(path, f.lat, f.lon, elev, f.hdg);
    agN.setValue("lat", f.lat); agN.setValue("lon", f.lon); agN.setValue("hdg", f.hdg);
    agN.setValue("length-ft", f.L * M2FT); agN.setValue("width-ft", f.W * M2FT);
    setStatus();
    var p = geo.aircraft_position();
    tell(sprintf("Ag job: %s, %d acres at %s (%s). The field is %.1f nm at %d o'clock, rows run %03d/%03d, %d by %d ft (orange edge). %s at %d gal/acre, %s AGL or lower. %s",
        o[i].job.name, o[i].acres, usd(o[i].pay), o[i].job.crop, distM(p.lat(), p.lon(), f.lat, f.lon) / NM,
        clockOf(bearingDeg(p.lat(), p.lon(), f.lat, f.lon), getprop("/orientation/heading-deg") or 0),
        f.hdg, math.fmod(f.hdg + 180, 360), f.L * M2FT, f.W * M2FT, o[i].job.kind == "seed" ? "Seed" : "Spray", o[i].job.gpa,
        o[i].job.kind == "seed" ? "40 ft" : "20 ft",
        job.hopper > 0 ? sprintf("Hopper loaded: %d gal.", job.hopper) : "Land and load the hopper (Career > Reload the hopper)."), 16);
    if (agTimer == nil) agTimer = maketimer(0.25, func { var e = []; call(agTick, [], nil, nil, e); if (size(e)) logprint(LOG_ALERT, "mga-career: ag: ", e[0], " at ", e[1], ":", e[2]); });
    agTimer.start();
    return job;
};

var swathM = func { (getprop("/sim/mga-lightbar/swath-width-ft") or 50) * FT2M };

# One step of the job at a position; the timer feeds it the aircraft, a test can feed it anything.
var agSample = func(lat, lon, aglFt, dt) {
    if (job == nil) return;
    var R = agRules();
    var uv = fieldUV(job.f, lat, lon);
    var inside = inField(job.f, uv);
    var maxAgl = job.o.job.kind == "seed" ? R["seed-max-agl-ft"] : R["spray-max-agl-ft"];
    if (setting("ag/auto-boom", 1))
        setprop("/controls/ag/spray", inside and aglFt <= maxAgl and job.hopper > 0 ? 1 : 0);
    var spray = getprop("/controls/ag/spray") ? 1 : 0;
    if (inside and !job.entered) { job.entered = 1; tell("Over the field. Keep the passes one swath apart (the lightbar steps them).", 6); }
    if (spray and job.hopper > 0 and job.last != nil) {
        var du = uv[0] - job.last[0]; var dv = uv[1] - job.last[1];
        var d = math.sqrt(du * du + dv * dv);
        if (d < 200) {
            var w = swathM();
            job.hopper = maxv(0, job.hopper - job.o.job.gpa * w * d / ACRE_M2);
            if (aglFt <= maxAgl) coverSwath(job.f, job.cov, job.last, uv, w);
        }
        if (job.hopper <= 0) {
            setprop("/controls/ag/spray", 0);
            if (!job.emptyTold) { job.emptyTold = 1; tell(sprintf("Hopper empty at %d%% covered: land and reload (Career > Reload the hopper).", coverFrac(job.cov) * 100), 10); }
        }
    }
    job.last = uv;
    var fu = getprop("/consumables/fuel/total-fuel-gal");
    if (fu != nil and job.fuel != nil and fu < job.fuel) job.fuelUsed += job.fuel - fu;
    job.fuel = fu;
    if (coverFrac(job.cov) >= R["done-fraction"]) finishJob(1);
};

var agTick = func {
    if (job == nil) { agTimer.stop(); return; }
    agSample(getprop("/position/latitude-deg"), getprop("/position/longitude-deg"), getprop("/position/altitude-agl-ft") or 0, 0.25);
    if (job != nil) {
        var t = getprop("/sim/time/elapsed-sec") or 0;
        if (t - (job["st"] or 0) > 2) { job.st = t; setStatus(); }
    }
};

var reloadHopper = func {
    if (job == nil) { tell("No ag job on."); return; }
    if (!onGround() or (getprop("/velocities/groundspeed-kt") or 0) > 2) { tell("Stop on the ground at the strip to load the hopper."); return; }
    job.hopper = job.cap; job.emptyTold = 0; setStatus();
    tell(sprintf("Hopper loaded: %d gal of %s.", job.cap, job.o.job.kind == "seed" ? "seed" : "mix"), 6);
};

var finishJob = func(full) {
    if (job == nil) return;
    var j = job;
    job = nil;
    if (j.model != nil) j.model.remove();
    setprop("/controls/ag/spray", 0);
    var frac = coverFrac(j.cov);
    var acres = full ? j.o.acres : int(j.o.acres * frac * 10) / 10;
    var c = int(acres * rateOf(j.o.job) * 100 + 0.5);
    agN.setValue("status", "no ag job");
    agN.setValue("last-acres", acres);
    if (c <= 0) { tell("Ag job called off: nothing applied, nothing billed.", 6); return; }
    var x = {job: j.o.job.id, crop: j.o.job.crop, acres_billed: acres, field_acres: j.o.acres, coverage: int(frac * 1000) / 1000,
             rate_per_acre: rateOf(j.o.job)};
    var tf = agN.getValue("test-fuel-gal");          # tests: fuel the job "burned"
    if (tf != nil and tf > 0) j.fuelUsed += tf;
    var gal = int(j.fuelUsed * 10 + 0.5) / 10;
    if (turbine()) x.farm_jet_gal = gal; else x.farm_avgas_gal = gal;
    post("job", c, sprintf("%s: %s acres at %s/acre", j.o.job.name, acres, usd(rateOf(j.o.job))), x);
    tell(sprintf("%s %s: billed %s acres, %s. Balance %s", j.o.job.name, full ? "done" : "called off", acres,
         money(c), money(balance())), 10);
};
var callOffJob = func { if (job == nil) tell("No ag job on."); else finishJob(0); };

var agInit = func {
    agRules();
    loadPrices();
    fetchPrices();
    agN.setValue("status", "no ag job");
};
