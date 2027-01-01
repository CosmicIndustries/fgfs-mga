# mga-oxygen core: the B-17's oxygen system, crew breathing and hypoxia as plain functions on plain hashes
# (no property tree), so tests/oxygen-core-test.nas can fly whole missions with nasal-run (fgfs-mga,
# GPL-2.0-or-later, 2027-01-01).
#
# Sources (public domain US government works; numbers marked "estimate" are ours, see DECISIONS.md):
#   [SAA] Army Air Forces, "Survival at Altitude for Heavy and Very Heavy Bomber Crews" (1944),
#         Project Gutenberg #66809: A-12 regulator, flow indicator, K-1 gauge, 18 G-1 cylinders in four
#         systems, "5 man-hours per G-1 cylinder" duration formula, emergency valve, time of useful
#         consciousness, masks on above 10,000 ft and from the ground up at night, checks every 10-15 min
#         above 20,000 ft, "over 28,000 feet switch Auto-Mix to OFF", frozen masks, 50 psi floor.
#   [PTM] AAF "B-17 Pilot Training Manual" (1943), Oxygen: squeeze a freezing mask, oxygen from the
#         ground up at night.
#   [SOP] 303rd Bomb Group (H), "Oxygen and Equipment" SOP, 15 October 1944: oxygen check every five
#         minutes while the crew is on oxygen; Auto-Mix ON is normal.
#   [AC]  FAA AC 61-107B, time of useful consciousness at 18,000 and 22,000 ft (the 1944 manual gives
#         none below 26,000 ft).

var AIR_O2 = 0.2095;          # oxygen fraction of air
var WATER_MMHG = 47;          # water vapour in the lungs at 37 C
var P0_MMHG = 760;
var T_FILL_K = 288.15;        # cylinders are charged at 15 C (estimate: a mild ground day)
var FULL_PSI = 425;           # [SAA] "all register in the neighborhood of 425 pounds" before flight
var MIN_PSI = 50;             # [SAA] "don't run the pressure down under 50 pounds"
var MH_PER_CYL = 5;           # [SAA] man-hours per G-1 cylinder at 400 psi (duration formula)

# Piecewise-linear lookup; tbl = [[x, y], ...] with x rising. Clamps at both ends.
var interp = func(x, tbl) {
    if (x <= tbl[0][0]) return tbl[0][1];
    for (var i = 1; i < size(tbl); i += 1)
        if (x <= tbl[i][0]) {
            var a = tbl[i - 1]; var b = tbl[i];
            return a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]);
        }
    return tbl[size(tbl) - 1][1];
};
var clamp01 = func(x) { return x < 0 ? 0 : (x > 1 ? 1 : x); };

# ICAO standard atmosphere, troposphere (the B-17 stays below 36,000 ft).
var std_p_mmhg = func(alt_ft) { return P0_MMHG * math.pow(1 - 6.8756e-6 * alt_ft, 5.2559); };
var pressure_alt_ft = func(p_mmhg) { return (1 - math.pow(p_mmhg / P0_MMHG, 0.190263)) / 6.8756e-6; };

# A-12 diluter-demand regulator, AUTO-MIX ON: share of each breath that comes from the cylinders, by cabin
# pressure altitude. [SAA]: about 30% at 10,000 ft, 65% at 18,000, 85% at 26,000, 100% at 30,000.
# Sea level 0% is an estimate (the aneroid keeps the oxygen valve nearly shut near the ground).
var AUTOMIX = [[0, 0.0], [10000, 0.30], [18000, 0.65], [26000, 0.85], [30000, 1.0]];
var automix_share = func(cabin_ft) { return interp(cabin_ft, AUTOMIX); };

# [SAA]: do not use a system under 50 to 75 psi, the flow is weak. Estimate: full demand met down to 50 psi,
# falling to none at 5 psi.
var supply_factor = func(psi) { return psi >= MIN_PSI ? 1 : (psi <= 5 ? 0 : (psi - 5) / (MIN_PSI - 5)); };

# Share of what a man breathes that is cylinder gas. Whatever the regulator can't give him he breathes as
# air (through the A-12's air port with AUTO-MIX ON, or round the edge of the mask with it OFF).
var cyl_share = func(automix_on, cabin_ft, psi, flow) {
    var s = automix_on ? automix_share(cabin_ft) : 1.0;
    return s * supply_factor(psi) * clamp01(flow);
};
var fio2 = func(share, leak) {
    var mix = share + (1 - share) * AIR_O2;
    return mix * (1 - leak) + AIR_O2 * leak;
};

# Equivalent air altitude: the altitude where breathing plain air gives the same inspired oxygen pressure.
var eaa_ft = func(p_mmhg, fi) {
    var pio2 = (p_mmhg - WATER_MMHG) * fi;
    var pb = pio2 / AIR_O2 + WATER_MMHG;
    if (pb >= P0_MMHG) return 0;
    return pressure_alt_ft(pb);
};

# Time of useful consciousness (seconds) by equivalent air altitude. [SAA] 26,000 ft 4-6 min, 28,000 ft 2-4,
# 30,000 ft 1-2, 38,000 ft 30 s or less (middles used); [AC] 18,000 ft 20-30 min, 22,000 ft 5-10 min,
# 35,000 ft 30-60 s. Below 17,000 ft nobody passes out (estimate; vision and judgement still suffer).
var TUC = [[18000, 1500], [22000, 450], [26000, 300], [28000, 180], [30000, 90], [35000, 45], [38000, 25]];
var debt_rate = func(eaa) {                 # fraction of "useful consciousness" used per second
    if (eaa < 17000) return 0;
    if (eaa < 18000) return (eaa - 17000) / 1000 / 1500;
    return 1 / interp(eaa, TUC);
};
var RECOVER_S = 20;                         # estimate: a man comes round 15-30 s after good oxygen

# Blood oxygen saturation (%) by equivalent air altitude, rough values (estimate) for the nail colour.
var SPO2 = [[0, 98], [5000, 96], [10000, 90], [14000, 85], [18000, 78], [22000, 70], [25000, 62], [30000, 50], [38000, 35]];
var spo2 = func(eaa) { return interp(eaa, SPO2); };
var BLUE_SPO2 = 82;                          # [SAA] blue nails: check mask and connections (cyanosis, estimate)

# States from the consciousness debt: 0 fine, 1 hazy (slow, forgets to squeeze his mask), 2 out.
var HAZY = 0.4;
var state_of = func(debt) { return debt >= 1 ? 2 : (debt >= HAZY ? 1 : 0); };

# Cylinder gas is counted in man-hours at 400 psi and 15 C, the 1944 formula's unit.
var psi_of = func(mh, cyls, temp_k) { return 400 * mh / (MH_PER_CYL * cyls) * temp_k / T_FILL_K; };
var mh_of = func(psi, cyls, temp_k) { return psi / 400 * MH_PER_CYL * cyls * T_FILL_K / temp_k; };
var CYL_TAU_S = 1800;                        # estimate: steel cylinders in the fuselage cool in about half an hour

# One "man-hour" is what one man uses in an hour at 25,000 ft, AUTO-MIX ON, the altitude the formula was
# written for (estimate). A man at another altitude uses cylinder gas in proportion to the share he draws
# times the cabin pressure (the regulator meters volume at cabin pressure).
var U_REF = automix_share(25000) * std_p_mmhg(25000) / P0_MMHG;
var use_mh_per_h = func(share, leak, p_mmhg, activity) {
    return share * (1 - leak) * p_mmhg / P0_MMHG * activity / U_REF;
};
# [SAA] the EMERGENCY valve: "a whole system can be depleted in an hour or less if opened only a quarter of a
# turn". A quarter turn (0.25) is 30 man-hours an hour, enough to empty the 5-cylinder front left system at
# 425 psi in about 53 minutes. One full turn = 120 (estimate, linear in turns).
var EMERG_MH_PER_TURN = 120;

# Mask ice. [PTM] "vapor in your breath will freeze in the mask"; [SAA] work the mask at regular intervals.
# Estimate: at -40 C an unattended A-14 inlet clogs in 20 minutes, slower in proportion as it gets warmer.
var ice_per_s = func(temp_c) { return temp_c >= 0 ? 0 : (-temp_c / 40) / 1200; };
var mask_flow = func(ice) { return ice < 0.6 ? 1 : clamp01((1 - ice) / 0.4); };

# B-17G oxygen systems [SAA]: 18 G-1 cylinders in four systems; cylinder counts and crew per system from the
# manual's worked examples (front left 5, front right 4, left rear 6, right rear 3). In the B-17G the ball
# turret is fed from the right rear system.
var new_systems = func(psi, temp_k) {
    var s = [];
    foreach (var d; [["front-left", "Front left", 5], ["front-right", "Front right", 4],
                     ["left-rear", "Left rear", 6], ["right-rear", "Right rear", 3]])
        append(s, {id: d[0], name: d[1], cyls: d[2], temp_k: temp_k, mh: mh_of(psi, d[2], temp_k), psi: psi,
                   warned: 0});
    return s;
};
# [id, name, system index, activity (estimate: pilots flying 1.1, standing gunners and the engineer more),
#  moves about the ship (can pull his hose loose), feet aft of the nose (estimate, for walking times)]
var STATIONS = [
    ["pilot", "Pilot", 0, 1.1, 0, 20], ["copilot", "Copilot", 1, 1.1, 0, 20],
    ["bombardier", "Bombardier", 1, 1.0, 0, 4], ["navigator", "Navigator", 0, 1.0, 0, 10],
    ["engineer", "Engineer", 1, 1.2, 1, 24], ["radio", "Radio operator", 2, 1.0, 1, 40],
    ["ball", "Ball turret", 3, 1.0, 0, 50], ["left-waist", "Left waist", 2, 1.3, 1, 56],
    ["right-waist", "Right waist", 3, 1.3, 1, 56], ["tail", "Tail", 2, 1.0, 0, 72]];
var new_crew = func {
    var c = [];
    foreach (var d; STATIONS)
        append(c, {id: d[0], name: d[1], sys: d[2], activity: d[3], mobile: d[4], x_ft: d[5],
                   mask: 0, hose: 1, leak: 0, ice: 0, automix: 1, emerg: 0,
                   debt: 0, out_s: 0, phase: 0, blinker: 0, breathing: 0, fi: AIR_O2, eaa: 0, sat: 98,
                   next_squeeze: 300, task: nil, bottle_s: 0, away: 0});
    return c;
};

# Breathing: 14 a minute at rest (estimate), faster when hazy, slower and shallow when out. The inhale is the
# first 40% of the breath. The flow indicator opens while gas flows through the regulator [SAA]: on each
# demand breath, or all the time with the EMERGENCY valve open. It says nothing about HOW MUCH oxygen a man
# gets [SAA], so a leaking mask still blinks.
var breaths_per_min = func(st, activity) { return st == 2 ? 10 : (st == 1 ? 20 : 14 * activity / 1.1); };

# One crewman, dt seconds. env: {p_mmhg, temp_c}. sys: his system (hash). Returns cylinder man-hours used.
var breathe = func(m, sys, env, dt) {
    var cabin_ft = pressure_alt_ft(env.p_mmhg);
    var st = state_of(m.debt);
    m.phase += dt * breaths_per_min(st, m.activity) / 60;
    m.phase -= int(m.phase);
    var inhale = m.phase < 0.4;
    var used = 0; var share = 0; var leak = m.leak;
    if (m.away) {                                  # on a walk-around bottle (A-4 with A-13 regulator, 100%)
        share = m.bottle_s > 0 ? 1 : 0; leak = 0;
        m.bottle_s -= dt;
        m.blinker = 0;                             # his own station's indicator has nobody on it
    } elsif (m.mask and m.hose) {
        var flow = mask_flow(m.ice);
        share = cyl_share(m.automix, cabin_ft, sys.psi, flow);
        used = use_mh_per_h(share, leak, env.p_mmhg, m.activity) * dt / 3600;
        var flowing = flow > 0.05 and supply_factor(sys.psi) > 0 and (inhale or m.emerg > 0);
        if (m.emerg > 0 and supply_factor(sys.psi) > 0) flowing = 1;
        m.blinker = flowing ? 1 : 0;
        m.ice += ice_per_s(env.temp_c) * dt * (st == 2 ? 0.7 : 1);
        if (m.ice > 1) m.ice = 1;
    } else {
        m.blinker = (m.emerg > 0 and supply_factor(sys.psi) > 0) ? 1 : 0;   # free flow into a loose hose
    }
    if (m.emerg > 0 and m.mask and m.hose and supply_factor(sys.psi) > 0) {
        share = 1; leak = 0;                       # free flow fills the mask with oxygen
    }
    if (m.emerg > 0) used += EMERG_MH_PER_TURN * m.emerg * supply_factor(sys.psi) * dt / 3600;
    m.breathing = inhale;
    m.fi = fio2(share, leak);
    m.eaa = eaa_ft(env.p_mmhg, m.fi);
    m.sat = spo2(m.eaa);
    var r = debt_rate(m.eaa);
    if (r > 0) m.debt += r * dt;
    elsif (m.eaa < 12000) m.debt -= m.debt * (1 - math.exp(-dt / RECOVER_S)) + 0.002 * dt;
    if (m.debt < 0) m.debt = 0;
    if (m.debt > 3) m.debt = 3;                    # keeps recovery times sane after long spells out
    m.out_s = state_of(m.debt) == 2 ? m.out_s + dt : 0;
    return used;
};

# Gas and cylinder temperature for one system over dt seconds.
var system_step = func(s, used_mh, cabin_temp_k, dt) {
    s.mh -= used_mh; if (s.mh < 0) s.mh = 0;
    s.temp_k += (cabin_temp_k - s.temp_k) * (1 - math.exp(-dt / CYL_TAU_S));
    s.psi = psi_of(s.mh, s.cyls, s.temp_k);
};

# Whole ship, one step. Crew behaviour that follows the manual (masks on at 10,000 ft, AUTO-MIX OFF over
# 28,000 ft, squeezing the mask) is in crew_habits, called first by the add-on, so tests can switch it off.
var step = func(crew, systems, env, dt) {
    var used = [0, 0, 0, 0];
    foreach (var m; crew) used[m.sys] += breathe(m, systems[m.sys], env, dt);
    forindex (var i; systems) system_step(systems[i], used[i], env.temp_c + 273.15, dt);
};

# Crew habits from the manuals. opt: {night, pilot_manual (the player puts his own mask on), rand (0..1)}.
# Returns a list of [station index, what he did] for the log.
var crew_habits = func(crew, env, dt, opt) {
    var did = [];
    var cabin_ft = pressure_alt_ft(env.p_mmhg);
    forindex (var i; crew) {
        var m = crew[i];
        if (m.away) continue;
        var st = state_of(m.debt);
        if (st != 0) continue;                     # a hazy or unconscious man does nothing for himself
        if (i == 0 and opt.pilot_manual) continue;
        var want = cabin_ft > 10000 or opt.night;  # [SAA] above 10,000 ft; from the ground up at night
        if (want and !m.mask) { m.mask = 1; append(did, [i, "mask on"]); }
        if (!want and m.mask and cabin_ft < 9000) { m.mask = 0; m.ice = 0; append(did, [i, "mask off"]); }
        if (m.mask) {
            var wantOff = cabin_ft > 28000 or m.sat < BLUE_SPO2;   # [SAA] over 28,000 ft; or blue above 20,000
            if (wantOff and m.automix) { m.automix = 0; append(did, [i, "auto-mix off"]); }
            if (!wantOff and !m.automix and cabin_ft < 27000 and m.sat >= 88) { m.automix = 1; append(did, [i, "auto-mix on"]); }
            if (!m.hose and opt.rand() < dt / 60) { m.hose = 1; append(did, [i, "hose back on"]); }
            m.next_squeeze -= dt;
            if (m.next_squeeze <= 0) {
                if (m.ice > 0.3) append(did, [i, "squeezed the ice out of his mask"]);
                m.ice = 0;
                m.next_squeeze = 180 + 420 * opt.rand();   # estimate: every 3 to 10 minutes
            }
        }
    }
    return did;
};
