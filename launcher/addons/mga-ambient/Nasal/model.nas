# mga-ambient model: how loud each background sound is, from the sim's own state (fgfs-mga, GPL-2.0-or-later),
# 2026-12-24. Pure Nasal (no property tree), so nasal-run can test it.
#
# Every level is an A-weighted sound level in dBA at the listener, outdoors at ground level unless a line says
# otherwise. Gain 1.0 on a clip levelled like the real-sounds engine pack is the cockpit in cruise (REF_DBA).
#
# EVIDENCE: the numbers are ENGINEERING ESTIMATES taken from published ranges, not measurements at KEZM,
# KCON or any one field:
#  - Light GA cabin in cruise 85-100 dBA (FAA and AOPA noise surveys quote this range); 92 is used.
#  - Rain: light rain about 45-50 dBA, heavy rain 60-70 dBA outdoors (environmental noise surveys of
#    rain); fitted as 48 + 12 log10(R) with R the rain rate in mm/h.
#  - Wind in vegetation: rural background rises about 2-2.5 dB per m/s of wind (wind-farm background
#    surveys, e.g. ETSU-R-97 curves); 25 + 2.5 v dBA.
#  - Dawn chorus 50-60 dBA in woodland in spring; winter calls well below that.
#  - Night crickets and katydids in a south-eastern US late summer 45-60 dBA; cicada choruses 60-75 dBA
#    in trees at midday in summer; a spring peeper chorus 55-65 dBA at a pond edge.
#  - Distant road traffic in a small town 40-55 dBA by day, about 6 dB less at night.
#  - Air absorption (ISO 9613-1, 20 C, 70 % RH): about 5 dB/km at 1 kHz, 9 at 2 kHz, 24 at 4 kHz.
#  - A closed light-aircraft cabin cuts outside sounds by about 20 dB.
#  - Single distant sounds (events): a dog's bark about 85 dBA at 5 m (published bark levels run 80-100 dB);
#    voices outdoors 66 dBA at 1 m for a raised voice (ANSI S3.5 speech levels: normal 60, raised 66, loud 72).
#    How often they happen is our estimate, not a measurement: dogs a few bouts an hour over built-up land, less
#    over farmland and at night; voices on an airfield by day.
#  - Sound on the wind (Embleton 1996, "Tutorial on sound propagation outdoors", J. Acoust. Soc. Am. 100): wind
#    bends sound down on the downwind side (a few dB louder) and up on the upwind side, where a shadow zone
#    beyond a few hundred metres takes 10-20 dB and more off. Used here: up to +3 dB downwind and up to -15 dB
#    upwind, in full once the wind reaches 5 m/s.
# Season tables are for the south-eastern United States (MGA's fields in Georgia); elsewhere they are
# only a rough guide.

var REF_DBA = 92.0;           # dBA that gain 1.0 stands for (cockpit, cruise)
var CABIN_LOSS_DB = 20.0;     # closed cabin, outside sounds
var CABIN_RAIN_DB = -4.0;     # rain on the parked cabin roof against the rain outdoors
var MIN_DBA = 25.0;           # quieter than this is not played
var GROUND_R_M = 3000.0;      # radius of the ground area whose sources are summed

var clamp01 = func(x) { x < 0 ? 0 : (x > 1 ? 1 : x) };
var ramp = func(x, a, b) {    # 0 at a, 1 at b, smooth between
    var t = clamp01((x - a) / (b - a));
    return t * t * (3 - 2 * t);
};
var bell = func(x, centre, half_width) {
    var d = (x - centre) / half_width;
    return math.exp(-d * d);
};
var log10 = func(x) { math.ln(x) / math.ln(10) };
var db = func(x) { x <= 1e-9 ? -90 : 10 * log10(x) };   # power ratio to dB
var month_of = func(table, month) {
    var m = int(month);
    return (m < 1 or m > 12) ? 1 : table[m - 1];
};

# --- tables (south-eastern US) ----------------------------------------------------------------------
var SONG_MONTH    = [0.10, 0.30, 0.70, 1.00, 1.00, 0.90, 0.60, 0.30, 0.20, 0.15, 0.10, 0.10];
var CALLS_MONTH   = [1.00, 0.90, 0.60, 0.30, 0.20, 0.20, 0.30, 0.50, 0.70, 0.90, 1.00, 1.00];
var CRICKET_MONTH = [0.00, 0.00, 0.05, 0.15, 0.40, 0.70, 1.00, 1.00, 1.00, 0.80, 0.30, 0.05];
var CICADA_MONTH  = [0.00, 0.00, 0.00, 0.00, 0.30, 0.90, 1.00, 1.00, 0.60, 0.10, 0.00, 0.00];
var FROG_MONTH    = [0.90, 1.00, 1.00, 0.60, 0.20, 0.10, 0.10, 0.10, 0.10, 0.20, 0.60, 0.80];   # spring peepers call Nov-Mar in Georgia

# How much of each habitat class holds the animal (0..1), for habitat fractions from geodinfo.
var HAB_BIRDS   = { forest: 1.0, scrub: 0.9, wet: 0.7, built: 0.6, open: 0.5, water: 0.2, barren: 0.1, unknown: 0.5 };
var HAB_CRICKET = { forest: 1.0, scrub: 1.0, wet: 1.0, open: 1.0, built: 0.7, water: 0.3, barren: 0.2, unknown: 0.7 };
var HAB_CICADA  = { forest: 1.0, scrub: 0.8, wet: 0.7, built: 0.6, open: 0.3, water: 0.2, barren: 0.1, unknown: 0.5 };
var HAB_WIND    = { forest: 1.0, scrub: 0.9, wet: 0.8, built: 0.7, open: 0.6, water: 0.6, barren: 0.4, unknown: 0.7 };

var habitat_mix = func(frac, table) {
    var s = 0; var w = 0;
    foreach (var k; keys(frac)) {
        var f = frac[k];
        s += f * (contains(table, k) ? table[k] : table.unknown);
        w += f;
    }
    return w > 0 ? s / w : table.unknown;
};

# Ground sources spread over an area: level change at height agl_m against standing on the ground (dB).
# Area source of radius GROUND_R_M seen from height he = sqrt(agl^2 + d0^2), plus air absorption alpha (dB/m).
var ground_falloff_db = func(agl_m, d0_m, alpha_db_m) {
    var h = agl_m > 0 ? agl_m : 0;
    var he2 = h * h + d0_m * d0_m;
    var R2 = GROUND_R_M * GROUND_R_M;
    var spread = math.ln(1 + R2 / he2) / math.ln(1 + R2 / (d0_m * d0_m));
    return db(spread) - alpha_db_m * (math.sqrt(he2) - d0_m);
};

# FlightGear's rain-norm: 1/3 light, 2/3 moderate, 1 heavy (METAR -RA, RA, +RA). Rain rate in mm/h.
var rain_rate = func(rain_norm) { 0.25 * math.pow(64, clamp01(rain_norm)) };   # 1, 4, 16 mm/h

# inputs: hash with sun_el (deg), morning (1 before local solar noon), month, temp_c (at the ground),
#   wind_mps (at the ground), rain_norm, raining_here (0 above the rain), agl_m, airspeed_mps,
#   inside (1 = cockpit view), habitat (hash class -> fraction, sums to 1)
# Returns a hash layer -> { dba: level at the listener, why: short text }.
var levels = func(s) {
    var out = {};
    var hab = s.habitat;
    var cabin = s.inside ? -CABIN_LOSS_DB : 0;
    var day = ramp(s.sun_el, -3, 5);
    var night = ramp(-s.sun_el, 0, 6);
    var wet_rain = (s.temp_c > 0 and s.raining_here) ? clamp01(s.rain_norm) : 0;   # below 0 C it is snow: quiet
    var R = rain_rate(wet_rain);
    var calm = 1 - 0.7 * ramp(s.wind_mps, 6, 14);

    # Rain on the ground and trees, heard outside.
    # Two recordings, light and heavy rain, cross-faded (equal power) from moderate to heavy.
    if (wet_rain > 0.02 and !s.inside) {
        var L = 48 + 12 * log10(R) + ground_falloff_db(s.agl_m, 10, 0.005);
        var hv = ramp(wet_rain, 0.4, 0.9);
        if (hv < 0.999) out["rain"] = { dba: L + db(1 - hv), why: sprintf("rain %.0f mm/h", R) };
        if (hv > 0.001) out["rain-heavy"] = { dba: L + db(hv), why: sprintf("heavy rain %.0f mm/h", R) };
    }
    # Rain drumming on the cabin, heard inside. Parked: a little under the rain outdoors (CABIN_RAIN_DB), so
    # closing the cabin is heard (the user on the board, Dec 24: "definitely dont feel a cabin buffer" at +6 dB).
    # Louder when the drops hit a moving aircraft (impact energy flux grows with (impact speed / fall speed)^3,
    # capped at +15 dB).
    if (wet_rain > 0.02 and s.inside) {
        var vt = 6.0;
        var vi = math.sqrt(s.airspeed_mps * s.airspeed_mps + vt * vt);
        var boost = 3 * db(vi / vt);
        if (boost > 15) boost = 15;
        out["rain-cabin"] = { dba: 48 + 12 * log10(R) + CABIN_RAIN_DB + boost,
                              why: sprintf("rain %.0f mm/h on the cabin at %.0f kt", R, s.airspeed_mps * 1.944) };
    }
    # Wind in trees and grass.
    if (s.wind_mps > 1)
        out["wind"] = { dba: 25 + 2.5 * (s.wind_mps > 19 ? 19 : s.wind_mps) + db(habitat_mix(hab, HAB_WIND))
                             + ground_falloff_db(s.agl_m, 5, 0.005) + cabin,
                        why: sprintf("wind %.0f kt", s.wind_mps * 1.944) };
    # Bird song: dawn chorus in the breeding season, quieter song through the day.
    var dawn = s.morning ? bell(s.sun_el, 2, 7) : 0.25 * bell(s.sun_el, 3, 6);
    var song = (dawn + 0.3 * day) * month_of(SONG_MONTH, s.month) * (1 - 0.9 * wet_rain) * calm
               * habitat_mix(hab, HAB_BIRDS);
    if (song > 0.001)
        out["birds-song"] = { dba: 58 + db(song) + ground_falloff_db(s.agl_m, 15, 0.015) + cabin,
                              why: s.morning and s.sun_el < 12 ? "dawn chorus" : "daytime song" };
    # Bird calls outside the breeding season (cardinals, wrens, jays in a Georgia winter).
    var calls = day * month_of(CALLS_MONTH, s.month) * (1 - 0.8 * wet_rain) * calm * habitat_mix(hab, HAB_BIRDS);
    if (calls > 0.001)
        out["birds-calls"] = { dba: 47 + db(calls) + ground_falloff_db(s.agl_m, 15, 0.015) + cabin,
                               why: "birds calling" };
    # Crickets and katydids: warm nights, late summer.
    var crk = (0.15 * day + night) * month_of(CRICKET_MONTH, s.month) * ramp(s.temp_c, 13, 20)
              * (1 - 0.7 * wet_rain) * (1 - 0.5 * ramp(s.wind_mps, 5, 12)) * habitat_mix(hab, HAB_CRICKET);
    if (crk > 0.001)
        out["insects-night"] = { dba: 54 + db(crk) + ground_falloff_db(s.agl_m, 10, 0.04) + cabin,
                                 why: sprintf("crickets and katydids, %.0f C", s.temp_c) };
    # Cicadas: hot summer days in the trees.
    var cic = ramp(s.sun_el, 5, 20) * month_of(CICADA_MONTH, s.month) * ramp(s.temp_c, 22, 28)
              * (1 - 0.9 * wet_rain) * habitat_mix(hab, HAB_CICADA);
    if (cic > 0.001)
        out["cicadas"] = { dba: 64 + db(cic) + ground_falloff_db(s.agl_m, 20, 0.03) + cabin,
                           why: sprintf("cicadas, %.0f C", s.temp_c) };
    # Frogs (spring peepers and chorus frogs): mild nights near wet land, Nov-Mar in Georgia, more in rain.
    var wetland = (contains(hab, "wet") ? hab.wet : 0) + 0.5 * (contains(hab, "water") ? hab.water : 0);
    var frog = night * month_of(FROG_MONTH, s.month) * ramp(s.temp_c, 4, 10) * (1 + 0.3 * wet_rain)
               * clamp01(0.05 + 3 * wetland);
    if (frog > 0.001)
        out["frogs"] = { dba: 60 + db(frog) + ground_falloff_db(s.agl_m, 30, 0.014) + cabin,
                         why: sprintf("frogs near wet ground, %.0f C", s.temp_c) };
    # Distant road traffic over built-up land.
    var built = contains(hab, "built") ? hab.built : 0;
    if (built > 0.05)
        out["traffic"] = { dba: 38 + 15 * built - 6 * ramp(-s.sun_el, 3, 10)
                                + ground_falloff_db(s.agl_m, 50, 0.004) + cabin,
                           why: sprintf("town traffic (%.0f%% built-up)", 100 * built) };
    foreach (var k; keys(out))
        if (out[k].dba < MIN_DBA) delete(out, k);
    return out;
};

# --- single distant sounds carried on the wind ---------------------------------------------------------
var EVENTS = {
    # src_dba at src_m: level of the loudest second; d_min/d_max: where the source is, metres along the ground
    dogs:   { src_dba: 85, src_m: 5, d_min: 120, d_max: 900, alpha: 0.005 },
    voices: { src_dba: 66, src_m: 1, d_min: 25,  d_max: 180, alpha: 0.005 },
};

# Wind's effect on a sound d_m away. cos_down: +1 when the listener is straight downwind of the source,
# -1 straight upwind. Returns dB (positive = louder).
var wind_db = func(d_m, cos_down, wind_mps) {
    var k = clamp01(wind_mps / 5);
    if (cos_down >= 0) return 3 * cos_down * k * ramp(d_m, 30, 200);
    return -15 * (-cos_down) * k * ramp(d_m, 80, 400);
};

# Level of one event at the listener (dBA, loudest second): spreading from the source, air absorption, the
# wind, the cabin. d_m along the ground; the listener is agl_m up.
var event_dba = func(name, d_m, agl_m, cos_down, wind_mps, inside) {
    var e = EVENTS[name];
    var h = agl_m > 0 ? agl_m : 0;
    var r = math.sqrt(d_m * d_m + h * h);
    if (r < e.src_m) r = e.src_m;
    return e.src_dba - 20 * log10(r / e.src_m) - e.alpha * (r - e.src_m) + wind_db(d_m, cos_down, wind_mps)
         - (inside ? CABIN_LOSS_DB : 0);
};

# How many events an hour, from the land around you (habitat, plus airfield: the share of samples on airport
# pavement or airport ground), the time of day and the rain. Returns hash name -> { per_h, why }.
var events = func(s) {
    var out = {};
    var hab = s.habitat;
    var day = ramp(s.sun_el, -3, 5);
    var wet_rain = (s.temp_c > 0 and s.raining_here) ? clamp01(s.rain_norm) : 0;
    var dry = 1 - 0.8 * wet_rain;                   # people and dogs stay in when it rains
    var low = 1 - ramp(s.agl_m, 300, 600);         # nothing from the ground up here
    var built = contains(hab, "built") ? hab.built : 0;
    var open = contains(hab, "open") ? hab.open : 0;
    var homes = clamp01(built + 0.3 * open);         # farmland has houses and dogs too, fewer
    var dogs = 6 * homes * (0.4 + 0.6 * day) * dry * low;
    if (dogs > 0.05) out["dogs"] = { per_h: dogs, why: sprintf("about %.0f an hour", dogs) };
    var field = clamp01((contains(s, "airfield") ? s.airfield : 0) / 0.3);
    var voices = 8 * field * (0.1 + 0.9 * day) * dry * low;
    if (voices > 0.05) out["voices"] = { per_h: voices, why: sprintf("about %.0f an hour, on the field", voices) };
    return out;
};

# Linear gain for a level, with the user's trim (dB, 0 = real).
var gain = func(dba, trim_db) {
    var g = math.pow(10, (dba + trim_db - REF_DBA) / 20);
    return g > 1 ? 1 : g;
};
