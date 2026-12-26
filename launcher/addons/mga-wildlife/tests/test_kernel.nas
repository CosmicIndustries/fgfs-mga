# Checks Nasal/kernel.nas against ambient.py/impact.py numbers (ref.nas from make_kernel_reference.py)
# and Nasal/activity.nas behaviour. Run by test_nasal.sh with nasal-run.
var fails = 0;
var near = func(a, b, tol) { var d = a - b; if (d < 0) d = -d; return d <= tol * (1 + (b < 0 ? -b : b)); };
var check = func(ok, what) { if (!ok) { fails += 1; print("FAIL ", what); } };

# --- kernel parity -------------------------------------------------------------------------------
var K = mgaWildlife_kernel;
var R = ref;
var limits = { sparrow: K.Limits(13.0, 8.0, 200.0, 25.0), dragonfly: K.Limits(9.0, 15.0, 360.0, 30.0) };
var configs = { sparrow: K.FlockConfig(12.0, 1.2, 1.6, 0.8, 0.45), dragonfly: K.FlockConfig(6.0, 1.5, 1.6, 0.0, 0.0) };
var agents = [];
foreach (var s; R.start) append(agents, K.Agent(s[0], s[1], s[2], s[3], s[4], s[5]));
for (var i = 0; i < R.steps; i += 1) {
    agents = K.advance_population(agents, R.dt, R.wind, limits, configs, K.Budget());
    check(agents != nil, "budget");
}
var worst = 0;
forindex (var i; R.expect) {
    var e = R.expect[i];
    var a = agents[i];
    check(a.id == e[0], "order " ~ e[0]);
    for (var k = 0; k < 3; k += 1) {
        check(near(a.pos[k], e[1][k], 1e-9), "pos " ~ e[0] ~ "[" ~ k ~ "] " ~ a.pos[k] ~ " vs " ~ e[1][k]);
        check(near(a.vel[k], e[2][k], 1e-9), "vel " ~ e[0] ~ "[" ~ k ~ "] " ~ a.vel[k] ~ " vs " ~ e[2][k]);
        var d = math.abs(a.pos[k] - e[1][k]); if (d > worst) worst = d;
    }
    check(near(a.energy_j, e[3], 1e-9), "energy " ~ e[0]);
    check(a.active == e[4], "active " ~ e[0]);
}
print("kernel parity: 12 agents x 40 steps, largest position difference ", worst, " m");
foreach (var c; R.contacts) {
    var t = K.swept_contact_time(c[0], c[1], c[2], c[3], c[4], c[5], c[6]);
    if (c[7] < 0) check(t == nil, "contact none " ~ c[1][0]);
    else check(t != nil and near(t, c[7], 1e-9), "contact time " ~ c[7]);
}

# --- extra acceleration stays within the species limit ----------------------------------------------
var lone = K.Agent("x", "sparrow", [0, 0, 5], [5, 0, 0], 0.0246, 500);
var pushed = K.step_agent(lone, [], 0.05, [0, 0, 0], limits.sparrow, configs.sparrow, [1000, 0, 0]);
check(near(pushed.vel[0], 5 + 8.0 * 0.05, 1e-9), "extra accel clamped to 8 m/s^2");

# --- activity --------------------------------------------------------------------------------------
var A = mgaWildlife_activity;
check(A.sparrow(-10, 2, 0, 15) == 0, "sparrows roost at night");
check(A.sparrow(20, 2, 0, 15) > 0.95, "sparrows about by day");
check(A.sparrow(20, 2, 1, 15) < 0.3, "sparrows shelter in rain");
check(A.midge_swarm(1, 0.5, 0, 22, 7) > 0.95, "midges swarm at a warm calm summer sunset");
check(A.midge_swarm(40, 0.5, 0, 22, 7) < 0.4, "fewer midge swarms at midday");
check(A.midge_swarm(1, 5.0, 0, 22, 7) == 0, "no midge swarms in a 5 m/s wind");
check(A.midge_swarm(1, 0.5, 0, 5, 7) == 0, "no midge swarms at 5 C");
check(A.midge_swarm(1, 0.5, 0, 10, 12) < 0.1, "a December evening at KEZM, 10 C: few swarms (none at the default density)");
check(A.midge_swarm(-20, 0.5, 0, 22, 7) == 0, "no swarms in full night");
check(A.dragonfly(30, 2, 0, 28, 7) > 0.95, "dragonflies on a hot summer day");
check(A.dragonfly(30, 2, 0, 12, 7) == 0, "no dragonflies at 12 C");
check(A.dragonfly(-8, 2, 0, 28, 7) == 0, "no dragonflies after dark");
check(A.aerial_insects(2, 0, 25, 7, 10) > 5 * A.aerial_insects(2, 0, 25, 7, 300), "fewer insects with height");

check(A.habitat_class("Ocean") == "water", "ocean is water");
check(A.habitat_class("BuiltUpCover") == "built", "built-up cover is built");
check(A.habitat_class("Railroad") == "built", "railroad is built");
check(A.habitat_class("Grassland") == "open", "grassland is open");
check(A.habitat_class("Marsh") == "wet", "marsh is wet");
check(A.habitat_class("MixedForest") == "forest", "forest");
check(A.habitat_class(nil) == "unknown", "no material is unknown");
check(A.habitat_class("pa_threshold") == "barren", "runway paint holds nothing");
check(A.habitat_class("Airport") == "open", "the airfield infield is open ground");
check(A.habitat_class("Town") == "built", "town is built");
check(A.habitat_class("SubUrban") == "built", "suburbs are built");

# --- holidays: December 24 red noses, Thanksgiving turkeys -------------------------------------------
var H = mgaWildlife_holidays;
foreach (var tg; [[2026, 26], [2027, 25], [2028, 23], [2029, 22], [2030, 28], [2024, 28]]) {
    check(H.is_thanksgiving(tg[0], 11, tg[1]), "Thanksgiving " ~ tg[0] ~ " is Nov " ~ tg[1]);
    check(!H.is_thanksgiving(tg[0], 11, tg[1] - 7), "a week before Thanksgiving " ~ tg[0] ~ " is not");
}
check(!H.is_thanksgiving(2026, 12, 24), "Dec 24 is not Thanksgiving");
check(H.weekday(2026, 12, 24) == 4, "Dec 24 2026 is a Thursday");
# Western Easter Sunday (published dates): 2000 Apr 23, 2008 Mar 23, 2011 Apr 24, 2019 Apr 21, 2024 Mar 31,
# 2025 Apr 20, 2026 Apr 5, 2027 Mar 28, 2038 Apr 25, 2285 Mar 22
foreach (var ed; [[2000, 4, 23], [2008, 3, 23], [2011, 4, 24], [2019, 4, 21], [2024, 3, 31], [2025, 4, 20],
                  [2026, 4, 5], [2027, 3, 28], [2038, 4, 25], [2285, 3, 22]]) {
    check(H.is_easter(ed[0], ed[1], ed[2]), "Easter " ~ ed[0] ~ " is " ~ ed[1] ~ "/" ~ ed[2]);
    check(H.weekday(ed[0], ed[1], ed[2]) == 0, "Easter " ~ ed[0] ~ " is a Sunday");
    check(!H.is_easter(ed[0], ed[1], ed[2] - 7 > 0 ? ed[2] - 7 : 1), "a week before Easter " ~ ed[0] ~ " is not");
}
var ld = H.local_date(2026, 12, 25, 3600, -5 * 3600);
check(ld[1] == 12 and ld[2] == 24, "01:00 UTC on Dec 25 is Dec 24 in Eastman");
ld = H.local_date(2026, 12, 31, 82800, 3 * 3600);
check(ld[0] == 2027 and ld[1] == 1 and ld[2] == 1, "late Dec 31 UTC is New Year's Day east of Greenwich");

# Songbird colour swaps: flocks are picked by Georgia's PIF breeding estimates; summer visitors gone in winter
var B = mgaWildlife_birds;
var share = func(month) {
    var n = {}; var N = 20000;
    for (var k = 0; k < N; k += 1) { var b = B.pick_bird((k + 0.5) / N, month); n[b.name] = (contains(n, b.name) ? n[b.name] : 0) + 1; }
    foreach (var k; keys(n)) n[k] /= N;
    return n;
};
var june = share(6); var jan = share(1);
var tot = 0; foreach (var b; B.BIRDS) tot += b.pif;
foreach (var b; B.BIRDS)
    check(math.abs((contains(june, b.name) ? june[b.name] : 0) - b.pif / tot) < 0.002, "June share of " ~ b.name ~ " is its PIF share");
foreach (var nm; ["blue-gray gnatcatcher", "indigo bunting", "blue grosbeak", "white-eyed vireo", "northern parula"])
    check(!contains(jan, nm), "no " ~ nm ~ " in January");
check(math.abs(jan["northern cardinal"] - 7800000 / (tot - 14000000 - 3200000 - 1800000 - 1600000 - 1100000)) < 0.002,
      "in January the birds that stay share the flocks");
check(B.bird_for(21.3, -157.9, 0.1, 6).name == "small songbird", "outside Georgia a flock is the plain small songbird");
check(B.bird_for(32.21, -83.0, 0.01, 6).name == "blue-gray gnatcatcher", "at Eastman in June the first pick is the commonest");
foreach (var bs; [["blue-gray gnatcatcher", 0.60], ["blue jay", 1.49], ["small songbird", 1.0]])
    foreach (var b; B.BIRDS) if (b.name == bs[0]) check(math.abs(B.bird_size(b) - bs[1]) < 0.01, b.name ~ " drawn at " ~ bs[1] ~ " of the model");

if (fails) { print(fails, " failed"); die("tests failed"); }
print("all passed");
