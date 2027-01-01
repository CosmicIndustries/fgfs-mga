# Unit tests for mga-oxygen/Nasal/core.nas against the 1944 manual's own numbers (run by oxygen-test.sh with
# nasal-run: prelude, core.nas, this file). Every check names its source.
var n = 0; var bad = 0;
var ok = func(what, cond, got="") { n += 1; if (!cond) { bad += 1; print("FAIL ", what, " (", got, ")"); } };
var near = func(what, got, want, tol) { ok(what, math.abs(got - want) <= tol, sprintf("%.3f want %.3f +-%.3f", got, want, tol)); };

# Atmosphere and the regulator table [SAA]
near("std pressure at 25,000 ft (mmHg)", std_p_mmhg(25000), 282.2, 1.5);
near("pressure altitude round trip", pressure_alt_ft(std_p_mmhg(27000)), 27000, 5);
near("auto-mix 10,000 ft", automix_share(10000), 0.30, 1e-9);
near("auto-mix 18,000 ft", automix_share(18000), 0.65, 1e-9);
near("auto-mix 26,000 ft", automix_share(26000), 0.85, 1e-9);
near("auto-mix 30,000 ft", automix_share(30000), 1.0, 1e-9);

# Equivalent air altitude: air is its own altitude; 100% oxygen at 30,000 ft is far better than sea-level air
near("EAA of air at 20,000 ft", eaa_ft(std_p_mmhg(20000), AIR_O2), 20000, 5);
ok("100% O2 at 30,000 ft is below 10,000 ft equivalent", eaa_ft(std_p_mmhg(30000), 1.0) < 10000, eaa_ft(std_p_mmhg(30000), 1.0));
ok("auto-mix ON at 25,000 ft keeps him below 12,000 ft equivalent",
   eaa_ft(std_p_mmhg(25000), fio2(automix_share(25000), 0)) < 12000, eaa_ft(std_p_mmhg(25000), fio2(automix_share(25000), 0)));

# Time of useful consciousness with no oxygen: fly a man with no mask at a fixed altitude, time to "out"
var tuc = func(alt) {
    var crew = new_crew(); var sys = new_systems(FULL_PSI, 250);
    var env = {p_mmhg: std_p_mmhg(alt), temp_c: -30};
    var t = 0;
    while (state_of(crew[9].debt) < 2 and t < 7200) { breathe(crew[9], sys[2], env, 0.5); t += 0.5; }
    return t;
};
var t26 = tuc(26000); ok("[SAA] 26,000 ft: out in 4 to 6 min", t26 >= 240 and t26 <= 360, t26);
var t28 = tuc(28000); ok("[SAA] 28,000 ft: out in 2 to 4 min", t28 >= 120 and t28 <= 240, t28);
var t30 = tuc(30000); ok("[SAA] 30,000 ft: out in 1 to 2 min", t30 >= 60 and t30 <= 120, t30);
var t38 = tuc(38000); ok("[SAA] 38,000 ft: out in 30 s or less", t38 <= 30, t38);
var t15 = tuc(15000); ok("15,000 ft: nobody passes out", t15 >= 7200, t15);

# Duration [SAA]: "Ships oxygen supply, charged to 450 pounds lasts 10 men from 7 to 9 hours" (Auto-Mix ON).
# Whole crew on oxygen at 25,000 ft, cylinders kept at the fill temperature so only use drains them.
var crew = new_crew(); var systems = new_systems(450, T_FILL_K);
foreach (var m; crew) m.mask = 1;
var env = {p_mmhg: std_p_mmhg(25000), temp_c: T_FILL_K - 273.15};
var t = 0; var first = nil;
while (t < 14 * 3600) {
    step(crew, systems, env, 10); t += 10;
    var low = 0; foreach (var s; systems) if (s.psi < MIN_PSI) low += 1;
    if (low and first == nil) first = t;
    if (low == 4) break;
}
var total = 0; foreach (var s; systems) total += s.cyls;
ok("18 G-1 cylinders in four systems", total == 18 and size(systems) == 4, total);
# The manual pools the ship: usable gas above 50 psi over the whole crew's use an hour.
var crew2 = new_crew(); var sys2 = new_systems(450, T_FILL_K);
foreach (var m; crew2) m.mask = 1;
var use = 0; foreach (var m; crew2) use += breathe(m, sys2[m.sys], env, 3600);
var usable = 0; foreach (var s; sys2) usable += s.mh - mh_of(MIN_PSI, s.cyls, T_FILL_K);
ok("[SAA] 10 men at 25,000 ft, 450 psi: the ship's supply lasts 7 to 9 h", usable / use >= 7 and usable / use <= 9, usable / use);
ok("first system (front right, 3 men on 4 cylinders) under 50 psi after 5.5 h", first > 5.5 * 3600, first / 3600);
ok("every system under 50 psi by 12.5 h", t <= 12.5 * 3600, t / 3600);
# The manual's own example: front left, 5 cylinders, pilot and navigator = 25 man-hours at 400 psi.
near("[SAA] front left at 400 psi holds 25 man-hours", mh_of(400, 5, T_FILL_K), 25, 1e-6);

# Emergency valve [SAA]: a quarter turn empties a whole system in an hour or less.
var crew = new_crew(); var systems = new_systems(FULL_PSI, T_FILL_K);
crew[0].mask = 1; crew[0].emerg = 0.25;
var t = 0;
while (systems[0].psi > 5 and t < 7200) { breathe(crew[0], systems[0], env, 1); system_step(systems[0], 0, T_FILL_K, 1); t += 1; }
# breathe() returns the use; do it properly:
var crew = new_crew(); var systems = new_systems(FULL_PSI, T_FILL_K);
crew[0].mask = 1; crew[0].emerg = 0.25;
var t = 0;
while (systems[0].psi > MIN_PSI and t < 7200) { var u = breathe(crew[0], systems[0], env, 1); system_step(systems[0], u, T_FILL_K, 1); t += 1; }
ok("[SAA] quarter-turn emergency empties front left to 50 psi in under an hour", t < 3600, t / 60);
ok("emergency valve holds the blinker open", crew[0].blinker == 1);

# Cooling alone drops the gauge [SAA: about 50 psi overnight]: 425 psi at 15 C read cold at -30 C.
var s = new_systems(FULL_PSI, T_FILL_K)[0];
for (var i = 0; i < 360; i += 1) system_step(s, 0, 243.15, 10);
ok("425 psi at 15 C reads 350-375 psi after an hour at -30 C", s.psi > 350 and s.psi < 375, s.psi);

# Blinker: blinks with the breath on a good mask; stops with the hose off, with a frozen mask, or empty.
var crew = new_crew(); var systems = new_systems(FULL_PSI, 250);
var m = crew[9]; m.mask = 1;
var env = {p_mmhg: std_p_mmhg(25000), temp_c: -35};
var opens = 0; var last = 0;
for (var i = 0; i < 600; i += 1) { breathe(m, systems[2], env, 0.1); if (m.blinker and !last) opens += 1; last = m.blinker; }
ok("blinker opens about 14 times a minute on a good mask", opens >= 11 and opens <= 17, opens);
m.hose = 0; opens = 0; last = 0;
for (var i = 0; i < 300; i += 1) { breathe(m, systems[2], env, 0.1); if (m.blinker and !last) opens += 1; last = m.blinker; }
ok("hose off: blinker stops", opens == 0, opens);
m.hose = 1; m.ice = 1; opens = 0;
for (var i = 0; i < 300; i += 1) { breathe(m, systems[2], env, 0.1); if (m.blinker and !last) opens += 1; last = m.blinker; }
ok("frozen mask: blinker stops", opens == 0, opens);
m.ice = 0; m.leak = 0.85; m.debt = 0; opens = 0;
for (var i = 0; i < 300; i += 1) { breathe(m, systems[2], env, 0.1); if (m.blinker and !last) opens += 1; last = m.blinker; }
ok("[SAA] leaking mask still blinks (it only shows that SOME oxygen flows)", opens > 3, opens);
ok("badly fitted mask (85% leak) at 25,000 ft turns his nails blue", m.sat < BLUE_SPO2, m.sat);

# Ice: unattended at -40 C the mask clogs in about 20 min; the blinker stops then.
var crew = new_crew(); var systems = new_systems(FULL_PSI, 250);
var m = crew[7]; m.mask = 1;
var env = {p_mmhg: std_p_mmhg(25000), temp_c: -40};
var t = 0;
while (m.blinker or m.breathing or m.ice < 1) { breathe(m, systems[2], env, 0.5); t += 0.5; if (t > 3600) break; }
ok("unattended mask at -40 C frozen shut in 18-25 min", t >= 18 * 60 and t <= 25 * 60, t / 60);

# A frozen mask puts him out at 25,000 ft within minutes; the emergency valve revives him.
var t = 0;
while (state_of(m.debt) < 2 and t < 1800) { breathe(m, systems[2], env, 0.5); t += 0.5; }
ok("frozen mask at 25,000 ft: out within 10 minutes", t < 600, t);
m.ice = 0; m.emerg = 0.25; t = 0;
while (state_of(m.debt) > 0 and t < 600) { breathe(m, systems[2], env, 0.5); t += 0.5; }
ok("[SAA] emergency valve revives an unconscious man within 2 minutes", t < 120, t);

# Habits: masks on above 10,000 ft, auto-mix OFF over 28,000 ft [SAA], pilot left to the player.
var crew = new_crew(); var r = func 0.5;
crew_habits(crew, {p_mmhg: std_p_mmhg(11000), temp_c: 0}, 1, {night: 0, pilot_manual: 1, rand: r});
ok("crew masks on at 11,000 ft", crew[9].mask and crew[1].mask);
ok("the player's own mask is his to put on", !crew[0].mask);
crew_habits(crew, {p_mmhg: std_p_mmhg(29000), temp_c: -40}, 1, {night: 0, pilot_manual: 1, rand: r});
ok("[SAA] auto-mix OFF over 28,000 ft", !crew[9].automix);
var crew = new_crew();
crew_habits(crew, {p_mmhg: std_p_mmhg(0), temp_c: 10}, 1, {night: 1, pilot_manual: 0, rand: r});
ok("[SAA] night: masks on from the ground up", crew[5].mask and crew[0].mask);

print(bad ? sprintf("%d of %d checks FAILED", bad, n) : sprintf("all %d checks passed", n));
