# Checks Nasal/model.nas (run by test_nasal.sh with nasal-run).
var fails = 0;
var check = func(ok, what) { if (!ok) { fails += 1; print("FAIL ", what); } };
var M = mgaAmbient_model;
var base = func(over) {
    var s = { sun_el: 40, morning: 1, month: 12, temp_c: 15, wind_mps: 2, rain_norm: 0, raining_here: 1,
              agl_m: 0, airspeed_mps: 0, inside: 0, habitat: { open: 0.5, forest: 0.3, built: 0.2 } };
    foreach (var k; keys(over)) s[k] = over[k];
    return s;
};
var join = func(v) { var s = ""; forindex (var i; v) s ~= (i ? ", " : "") ~ v[i]; return s; };
var has = func(lv, k) { contains(lv, k) };
var lvl = func(lv, k) { contains(lv, k) ? lv[k].dba : -99 };
var show = func(name, lv) {
    var t = [];
    foreach (var k; sort(keys(lv), cmp)) append(t, sprintf("%s %.1f", k, lv[k].dba));
    print(name, ": ", size(t) ? join(t) : "(nothing)");
};

# Gain and height helpers
check(math.abs(M.gain(92, 0) - 1) < 1e-9, "gain at the reference is 1");
check(math.abs(M.gain(72, 0) - 0.1) < 1e-9, "20 dB down is 0.1");
check(math.abs(M.gain(52, 10) - math.pow(10, -1.5)) < 1e-9, "trim adds dB");
check(M.gain(120, 0) == 1, "gain never above 1");
check(math.abs(M.ground_falloff_db(0, 15, 0.015)) < 1e-9, "no change on the ground");
check(M.ground_falloff_db(300, 15, 0.015) < -7, "1000 ft is much quieter for birds");
check(M.ground_falloff_db(300, 15, 0.015) < M.ground_falloff_db(100, 15, 0.015), "quieter the higher you go");
check(math.abs(M.rain_rate(1 / 3) - 1) < 1e-6 and math.abs(M.rain_rate(2 / 3) - 4) < 1e-6
      and math.abs(M.rain_rate(1) - 16) < 1e-6, "rain rates 1, 4, 16 mm/h");

# 1. A December noon in Georgia, dry, light wind, outside on the ground: birds calling, no summer insects.
var lv = M.levels(base({})); show("Dec noon", lv);
check(has(lv, "birds-calls") and lvl(lv, "birds-calls") > 35 and lvl(lv, "birds-calls") < 48, "winter calls 35-48 dBA");
check(lvl(lv, "birds-calls") > lvl(lv, "birds-song"), "winter: calls louder than song");
check(!has(lv, "cicadas"), "no cicadas in December");
check(!has(lv, "frogs"), "no frogs at noon");
check(has(lv, "traffic") and lvl(lv, "traffic") < 45, "a little town traffic");
check(!has(lv, "rain") and !has(lv, "rain-cabin"), "dry");

# 2. A mild December night near wetland: spring peepers, no birds.
lv = M.levels(base({ sun_el: -30, temp_c: 12, habitat: { wet: 0.2, forest: 0.4, open: 0.4 } })); show("Dec night wet", lv);
check(has(lv, "frogs") and lvl(lv, "frogs") > 50, "frogs on a mild winter night by wet land");
check(!has(lv, "birds-calls") and !has(lv, "birds-song"), "birds quiet at night");
lv = M.levels(base({ sun_el: -30, temp_c: 2, habitat: { wet: 0.2, open: 0.8 } }));
check(!has(lv, "frogs"), "no frogs at 2 C");

# 3. July: crickets at night, cicadas on a hot noon, dawn chorus in spring.
lv = M.levels(base({ month: 7, sun_el: -15, temp_c: 25 })); show("Jul night", lv);
check(lvl(lv, "insects-night") > 45, "July night insects");
lv = M.levels(base({ month: 7, sun_el: 70, temp_c: 32, habitat: { forest: 1 } })); show("Jul noon forest", lv);
check(lvl(lv, "cicadas") > 60, "cicadas on a hot July day in trees");
var dawn = M.levels(base({ month: 5, sun_el: 2, morning: 1, temp_c: 15, habitat: { forest: 1 } }));
var noon = M.levels(base({ month: 5, sun_el: 70, morning: 1, temp_c: 22, habitat: { forest: 1 } }));
show("May dawn forest", dawn);
check(lvl(dawn, "birds-song") > 55, "May dawn chorus over 55 dBA");
check(lvl(dawn, "birds-song") > lvl(noon, "birds-song") + 3, "dawn louder than noon");
check(lvl(M.levels(base({ month: 5, sun_el: 2, morning: 0, habitat: { forest: 1 } })), "birds-song") < lvl(dawn, "birds-song"),
      "evening quieter than the dawn chorus");

# 4. Rain: outside on the ground, then in the cabin, parked and flying.
lv = M.levels(base({ rain_norm: 2 / 3 })); show("moderate rain outside", lv);
var out_rain = 10 * math.ln(math.pow(10, lvl(lv, "rain") / 10) + math.pow(10, lvl(lv, "rain-heavy") / 10)) / math.ln(10);
check(math.abs(out_rain - (48 + 12 * math.ln(4) / math.ln(10))) < 0.1, "moderate rain 55 dBA outside, split over the two recordings");
check(lvl(lv, "birds-calls") < lvl(M.levels(base({})), "birds-calls") - 3, "birds quieter in rain");
lv = M.levels(base({ rain_norm: 1 })); check(!has(lv, "rain") and has(lv, "rain-heavy"), "heavy rain uses the heavy recording only");
var cab0 = M.levels(base({ rain_norm: 2 / 3, inside: 1 }));
var cab100 = M.levels(base({ rain_norm: 2 / 3, inside: 1, airspeed_mps: 51.4 }));
show("moderate rain cabin 100 kt", cab100);
check(!has(cab0, "rain") and has(cab0, "rain-cabin"), "inside: cabin rain, not outdoor rain");
check(math.abs(lvl(cab0, "rain-cabin") - (out_rain + 6)) < 0.2, "parked: cabin 6 dB over outdoor");
check(math.abs(lvl(cab100, "rain-cabin") - (out_rain + 21)) < 0.2, "flying: capped at 15 dB more");
check(lvl(cab100, "rain-cabin") < M.REF_DBA, "rain stays under the engine in cruise");
check(!has(M.levels(base({ rain_norm: 1, temp_c: -3 })), "rain-heavy"), "below 0 C it snows: quiet");
check(!has(M.levels(base({ rain_norm: 1, raining_here: 0 })), "rain-heavy"), "above the rain: none");

# 5. Height and the cabin.
var g = M.levels(base({}));
var h1 = M.levels(base({ agl_m: 305 }));
var h5 = M.levels(base({ agl_m: 1524 }));
check(lvl(h1, "birds-calls") < lvl(g, "birds-calls") - 7, "1000 ft: birds 7 dB or more down");
check(!has(h5, "birds-calls"), "5000 ft: no birds");
var cab = M.levels(base({ inside: 1 }));
check(math.abs(lvl(cab, "birds-calls") - (lvl(g, "birds-calls") - 20)) < 1e-6 or !has(cab, "birds-calls"), "cabin cuts 20 dB");

# 6. Wind grows with speed and is quiet when calm.
check(!has(M.levels(base({ wind_mps: 0.5 })), "wind"), "calm: no wind");
check(lvl(M.levels(base({ wind_mps: 10 })), "wind") > lvl(M.levels(base({ wind_mps: 4 })), "wind") + 10, "10 m/s far louder than 4");

print(fails ? sprintf("%d failed", fails) : "all passed");
