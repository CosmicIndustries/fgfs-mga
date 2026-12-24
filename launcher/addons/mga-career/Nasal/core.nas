# mga-career core: the money rules and the photo geometry, with no FlightGear calls, so the unit
# tests (../../tests/career-core-test.nas) can run them in SimGear's own interpreter.
# GPL-2.0-or-later.

var D2R = math.pi / 180;
var mx = func(a, b) { return a > b ? a : b; };
var absv = func(a) { return a < 0 ? -a : a; };
var lc = func(s) {
    s = s ~ "";
    var out = "";
    for (var i = 0; i < size(s); i += 1) out ~= chr(s[i] >= 65 and s[i] <= 90 ? s[i] + 32 : s[i]);
    return out;
};
var R2D = 180 / math.pi;
var M_PER_DEG_LAT = 111320;

# --------------------------------------------------------------- money

# Cents are kept as whole numbers inside the ledger so sums never drift.
var cents = func(dollars) { return math.round(dollars * 100); };

# "$1,234.50", "-$80.00"
var money = func(c) {
    var neg = c < 0;
    if (neg) c = -c;
    var d = int(c / 100);
    var rest = c - d * 100;
    var s = sprintf("%d", d);
    var out = "";
    var n = size(s);
    for (var i = 0; i < n; i += 1) {
        if (i > 0 and math.fmod(n - i, 3) == 0) out ~= ",";
        out ~= chr(s[i]);
    }
    return (neg ? "-$" : "$") ~ out ~ sprintf(".%02d", rest);
};

# Pay for a graded lesson. rule: {base, meets_bonus, not_yet_share}. Returns cents.
#   meets-standard: base * score/100 * (1 + meets_bonus)
#   not-yet:        base * score/100 * not_yet_share
#   incomplete or anything else: nothing
var lessonPay = func(rule, score, grade) {
    if (score == nil or score < 0) return 0;
    var s = (score > 100 ? 100 : score) / 100;
    if (grade == "meets-standard") return cents(rule.base * s * (1 + rule.meets_bonus));
    if (grade == "not-yet") return cents(rule.base * s * rule.not_yet_share);
    return 0;
};

# A Hobbs meter shows tenths of an hour and the school bills what it shows. hobbsBefore and
# hobbsAfter are the meter's exact hours; the bill is the change in the tenths shown, so the part of
# a tenth that wasn't shown yet carries over to the next flight like on the real meter.
var hobbsTenths = func(hours) { return int(hours * 10 + 1e-9); };
var rentalBill = func(hobbsBefore, hobbsAfter, ratePerHour) {
    var tenths = hobbsTenths(hobbsAfter) - hobbsTenths(hobbsBefore);
    if (tenths < 0) tenths = 0;
    return {tenths: tenths, cents: cents(tenths * ratePerHour / 10)};
};

# The rate line for an aircraft id: the first rule whose match words appear in the id
# (case-insensitive), else the default. rules: [{match: [words], rate, name}]
var rateFor = func(aircraftId, rules, dflt) {
    var a = lc(aircraftId or "");
    foreach (var r; rules) {
        foreach (var w; r.match) {
            if (w != "" and find(lc(w), a) >= 0) return r;
        }
    }
    return dflt;
};

# --------------------------------------------------------------- geometry

# Flat-earth offsets are fine for the few miles a photo or a sighting spans.
var nedOffset = func(lat0, lon0, alt0, lat1, lon1, alt1) {
    return [(lat1 - lat0) * M_PER_DEG_LAT,
            (lon1 - lon0) * M_PER_DEG_LAT * math.cos(lat0 * D2R),
            -(alt1 - alt0)];
};
var moveLatLon = func(lat, lon, brgDeg, distM) {
    var n = distM * math.cos(brgDeg * D2R);
    var e = distM * math.sin(brgDeg * D2R);
    return [lat + n / M_PER_DEG_LAT, lon + e / (M_PER_DEG_LAT * math.cos(lat * D2R))];
};
var distM = func(lat0, lon0, lat1, lon1) {
    var v = nedOffset(lat0, lon0, 0, lat1, lon1, 0);
    return math.sqrt(v[0] * v[0] + v[1] * v[1]);
};
var bearingDeg = func(lat0, lon0, lat1, lon1) {
    var v = nedOffset(lat0, lon0, 0, lat1, lon1, 0);
    var b = math.atan2(v[1], v[0]) * R2D;
    return b < 0 ? b + 360 : b;
};

# A bearing seen from a heading as a clock position: 12 dead ahead, 3 off the right wing.
var clockOf = func(brgDeg, hdgDeg) {
    var rel = math.fmod(brgDeg - hdgDeg + 720, 360);
    var h = int(rel / 30 + 0.5);
    return h == 0 or h == 12 ? 12 : h;
};
# Is this scenery material a paved surface (runway, taxiway, apron)? FlightGear's runway materials
# start pa_ (asphalt) or pc_ (concrete); aprons and taxiways are named Asphalt, Concrete or Tarmac.
var pavedName = func(name) {
    var n = name or "";
    if (size(n) >= 3 and (substr(n, 0, 3) == "pa_" or substr(n, 0, 3) == "pc_")) return 1;
    var l = lc(n);
    foreach (var w; ["asphalt", "concrete", "tarmac"]) if (find(w, l) >= 0) return 1;
    return 0;
};

# Where to stand beside a runway you're lined up on, in sight: `edge` m past the runway edge on your
# right (pass -cross for the left side), at most maxDeg off the nose and at least minAhead m ahead. cross: your offset from the
# centerline (m, + right); width: the runway's (m). Returns [ahead_m, right_m] from you.
var besideRunway = func(cross, width, edge, maxDeg, minAhead) {
    var right = width / 2 + edge - cross;
    var ahead = right / math.tan(maxDeg * D2R);
    if (ahead < minAhead) ahead = minAhead;
    return [ahead, right];
};

# A tip shown a little after the career starts. r in [0, 1) picks it. The last one is the
# Herobrine-style patch note (the old creepy Bigfoot really was taken out of the default; he's
# still in the files as model=creepy), shown about one start in twelve.
var START_TIPS = [
    "Tip: Ctrl-Q opens the Career window; Ctrl-O takes a photo on a Bigfoot hunt.",
    "Tip: lessons pay by their score, so a clean pattern pays the most.",
    "Tip: the Hobbs runs whenever the engine runs, and so does the rental.",
    "Tip: the Skymaster makes the best camera ship for a Bigfoot hunt.",
];
var CREEPY_NOTE = "Patch notes: removed creepy Bigfoot.";
var startTip = func(r) {
    if (r >= 11 / 12) return CREEPY_NOTE;
    var i = int(r * 12 / 11 * size(START_TIPS));
    return START_TIPS[i < size(START_TIPS) ? i : size(START_TIPS) - 1];
};

# ------------------------------------------------------------------ In-game Revenue Service math
var minv = func(a, b) { a < b ? a : b };
var maxv = func(a, b) { a > b ? a : b };
# A game, not tax advice. T is one year's rules from data/tax-rules.xml as a hash (see taxRules in
# irs.nas). Dollars in, dollars out.
var incomeTax = func(taxable, brackets) {
    var tax = 0;
    forindex (var i; brackets) {
        var lo = brackets[i][0];
        var hi = i + 1 < size(brackets) ? brackets[i + 1][0] : 1e15;
        if (taxable <= lo) break;
        tax += (minv(taxable, hi) - lo) * brackets[i][1];
    }
    return tax;
};

# One year's return for a self-employed pilot (Schedule C profit already less expenses).
# depreciation: this year's deduction; farmAvgas, farmJet: gallons used flying for farms.
var taxReturn = func(T, profit, depreciation = 0, farmAvgas = 0, farmJet = 0) {
    var net = profit - depreciation;
    var seBase = maxv(0, net) * T.se_factor;
    var se = seBase < T.se_minimum ? 0
           : T.ss_rate * minv(seBase, T.ss_wage_base) + T.medicare_rate * seBase;
    var agi = net - se / 2;
    var preQbi = maxv(0, agi - T.standard_deduction);
    var qbi = minv(T.qbi_rate * maxv(0, net - se / 2), T.qbi_rate * preQbi);
    var taxable = preQbi - qbi;
    var income = incomeTax(taxable, T.brackets);
    var credit = farmAvgas * T.avgas_farm_credit + farmJet * T.jet_farm_credit;
    var gaTaxable = maxv(0, agi - T.ga_standard_deduction);
    return {net: net, se: se, agi: agi, qbi: qbi, taxable: taxable, income_tax: income,
            fuel_credit: credit, federal: income + se - credit,
            ga_taxable: gaTaxable, georgia: gaTaxable * T.ga_rate};
};

# Days since 1970-01-01 for a calendar date (Howard Hinnant's days_from_civil).
var dayNumber = func(y, m, d) {
    y -= m <= 2;
    var era = math.floor(y / 400);
    var yoe = y - era * 400;
    var mp = math.mod(m + 9, 12);
    var doy = math.floor((153 * mp + 2) / 5) + d - 1;
    var doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy;
    return era * 146097 + doe - 719468;
};
# digits to a number, or nil; by hand because career.nas's own num() hides the built-in here
var intOf = func(t) {
    if (t == nil or size(t) == 0) return nil;
    var v = 0;
    for (var i = 0; i < size(t); i += 1) {
        var c = t[i] - 48;
        if (c < 0 or c > 9) return nil;
        v = v * 10 + c;
    }
    return v;
};
var dayOf = func(stamp) {     # "2026-12-24..." -> day number, or nil
    if (stamp == nil or size(stamp) < 10) return nil;
    var y = intOf(substr(stamp, 0, 4)); var m = intOf(substr(stamp, 5, 2)); var d = intOf(substr(stamp, 8, 2));
    return (y == nil or m == nil or d == nil) ? nil : dayNumber(y, m, d);
};

# The four estimated-tax installments of tax year y: due dates (Apr 15, Jun 15, Sep 15, Jan 15)
# and the period each covers for the annualized method (through Mar 31, May 31, Aug 31, Dec 31).
var installmentDays = func(y) {
    return [dayNumber(y, 4, 15), dayNumber(y, 6, 15), dayNumber(y, 9, 15), dayNumber(y + 1, 1, 15)];
};
var periodOf = func(m) { m <= 3 ? 0 : (m <= 5 ? 1 : (m <= 8 ? 2 : 3)) };
var AI_FACTOR = [4, 2.4, 1.5, 1];
var AI_PCT = [0.225, 0.45, 0.675, 0.90];

# Required installments (dollars, not cumulative) for a year, the smaller of the annualized
# installment (Form 2210 Schedule AI, from profit through each period) and the regular one
# (25% of the required annual payment: the smaller of 90% of this year's tax and 100% of last
# year's). priorTax nil: no prior-year return in career mode, so only the 90% rule.
# ytd: cumulative profit through the end of each period, 4 numbers. Owing under the minimum: none.
var requiredInstallments = func(T, ytd, yearTax, priorTax = nil) {
    var annual = 0.9 * yearTax;
    if (priorTax != nil) annual = minv(annual, priorTax);
    if (yearTax < T.estimate_minimum) return [0, 0, 0, 0];
    var out = []; var cumReq = 0;
    for (var k = 0; k < 4; k += 1) {
        var ai = maxv(0, taxReturn(T, ytd[k] * AI_FACTOR[k]).federal * AI_PCT[k]);
        var regular = annual * (k + 1) / 4;
        var cum = minv(ai, regular);
        var inst = maxv(0, cum - cumReq);
        append(out, inst);
        cumReq += inst;
    }
    return out;
};

# Underpayment penalty: each installment's unpaid part, from its due day until it is paid or the
# filing day (Apr 15 next year), at rate a year. payments: [[day, dollars], ...] in date order,
# applied to the earliest unpaid installment.
var estimatePenalty = func(required, due, payments, fileDay, rate) {
    var owed = [];
    foreach (var r; required) append(owed, r);
    var pen = 0;
    var pay = [];
    foreach (var p; payments) append(pay, [p[0], p[1]]);
    for (var k = 0; k < 4; k += 1) {
        var left = owed[k];
        foreach (var p; pay) {
            if (left <= 0) break;
            if (p[1] <= 0) continue;
            var use = minv(left, p[1]);
            if (p[0] > due[k]) pen += use * rate * (minv(p[0], fileDay) - due[k]) / 365;
            p[1] -= use; left -= use;
        }
        if (left > 0 and fileDay > due[k]) pen += left * rate * (fileDay - due[k]) / 365;
    }
    return pen;
};

# Straight-line building depreciation (39 years, mid-month): the deduction in tax year y for a
# building bought in month m of year y0 for basis dollars.
var buildingDepreciation = func(basis, years, y0, m, y) {
    if (y < y0) return 0;
    var perYear = basis / years;
    if (y == y0) return perYear * (12 - m + 0.5) / 12;
    var done = perYear * (12 - m + 0.5) / 12 + perYear * (y - y0 - 1);
    return maxv(0, minv(perYear, basis - done));
};

# --- Ag jobs: crop prices, fields and coverage (ag.nas uses these; pure, so they're unit-tested) ---

# a decimal number from text, or nil (the career's num() hides the built-in in this namespace)
var decOf = func(t) {
    if (t == nil) return nil;
    var v = 0; var sc = 0; var neg = 0; var any = 0;
    for (var i = 0; i < size(t); i += 1) {
        var c = t[i];
        if (c == 45 and i == 0) { neg = 1; continue; }
        if (c == 46) { if (sc) return nil; sc = 1; continue; }
        if (c < 48 or c > 57) return nil;
        any = 1;
        v = v * 10 + (c - 48);
        if (sc) sc *= 10;
    }
    if (!any) return nil;
    if (sc) v = v / sc;
    return neg ? -v : v;
};

# FRED's CSV (observation_date,SERIES,...; '#' lines skipped) -> {months: [...], SERIES: [values or nil]}
var priceTable = func(text) {
    var out = {months: []};
    var cols = nil;
    foreach (var raw; split("\n", text)) {
        var l = raw;
        if (size(l) and l[size(l) - 1] == 13) l = substr(l, 0, size(l) - 1);
        if (!size(l) or l[0] == 35) continue;
        var f = split(",", l);
        if (cols == nil) { cols = f; for (var i = 1; i < size(f); i += 1) out[f[i]] = []; continue; }
        append(out.months, substr(f[0], 0, 7));
        for (var i = 1; i < size(cols); i += 1) append(out[cols[i]], i < size(f) ? decOf(f[i]) : nil);
    }
    return out;
};

# The newest price against its own average over the months before it (up to `months`):
# {now, avg, month, factor}, factor clamped to lo..hi; nil if the series is missing.
var priceFactor = func(tbl, series, months = 60, lo = 0.5, hi = 1.5) {
    if (!contains(tbl, series)) return nil;
    var v = tbl[series];
    var k = size(v) - 1;
    while (k >= 0 and v[k] == nil) k -= 1;
    if (k < 1) return nil;
    var s = 0; var n = 0;
    for (var i = k - 1; i >= 0 and n < months; i -= 1) if (v[i] != nil) { s += v[i]; n += 1; }
    if (!n) return nil;
    var avg = s / n;
    var f = v[k] / avg;
    return {now: v[k], avg: avg, month: tbl.months[k], factor: f < lo ? lo : (f > hi ? hi : f)};
};

# A field: centre lat/lon, long axis heading hdg, length L and width W in metres.
var ACRE_M2 = 4046.8564224;
var fieldSize = func(acres, aspect = 2) {      # [L, W] for a rectangle aspect:1
    var w = math.sqrt(acres * ACRE_M2 / aspect);
    return [aspect * w, w];
};
# a point in the field's own frame: u along the long axis (toward hdg), v across (right +)
var fieldUV = func(f, lat, lon) {
    var o = nedOffset(f.lat, f.lon, 0, lat, lon, 0);
    var h = f.hdg * D2R;
    return [o[0] * math.cos(h) + o[1] * math.sin(h), -o[0] * math.sin(h) + o[1] * math.cos(h)];
};
var inField = func(f, uv) { absv(uv[0]) <= f.L / 2 and absv(uv[1]) <= f.W / 2 };
var fieldCorner = func(f, su, sv) {           # su, sv = +-1
    var h = f.hdg * D2R; var u = su * f.L / 2; var v = sv * f.W / 2;
    var n = u * math.cos(h) - v * math.sin(h); var e = u * math.sin(h) + v * math.cos(h);
    return [f.lat + n / M_PER_DEG_LAT, f.lon + e / (M_PER_DEG_LAT * math.cos(f.lat * D2R))];
};

# Coverage: cells du m along the field by dv m across (f.du / f.dv, else 20 by 3); a cell is covered
# once a swath's width has passed over its centre with the boom (or release machine) on.
var COVER_DU = 20; var COVER_DV = 3;
var cellU = func(f) { contains(f, "du") ? f.du : COVER_DU };
var cellV = func(f) { contains(f, "dv") ? f.dv : COVER_DV };
var newCover = func(f) {
    var nu = int(f.L / cellU(f)) + 1; var nv = int(f.W / cellV(f)) + 1;
    var c = setsize([], nu * nv);
    forindex (var i; c) c[i] = 0;
    return {nu: nu, nv: nv, cells: c, done: 0};
};
# a swath of width w (m) from uv0 to uv1; returns the cells newly covered
var coverSwath = func(f, cov, uv0, uv1, w) {
    var du = uv1[0] - uv0[0]; var dv = uv1[1] - uv0[1];
    var len = math.sqrt(du * du + dv * dv);
    var DU = cellU(f); var DV = cellV(f);
    var steps = int(len / (DU / 2)) + 1;
    var added = 0;
    for (var k = 0; k <= steps; k += 1) {
        var u = uv0[0] + du * k / steps; var v = uv0[1] + dv * k / steps;
        var iu = int((u + f.L / 2) / DU);
        if (u + f.L / 2 < 0 or iu >= cov.nu) continue;
        var a = int(math.ceil((v - w / 2 + f.W / 2) / DV - 0.5));
        var b = int(math.floor((v + w / 2 + f.W / 2) / DV - 0.5));
        if (a < 0) a = 0; if (b >= cov.nv) b = cov.nv - 1;
        for (var iv = a; iv <= b; iv += 1) {
            var i = iu * cov.nv + iv;
            if (!cov.cells[i]) { cov.cells[i] = 1; added += 1; }
        }
    }
    cov.done += added;
    return added;
};
var coverFrac = func(cov) { cov.done / (cov.nu * cov.nv) };

# A simple deterministic random stream (offers stay the same all week): value in [0, 1)
var lcg = func(seed) { var s = math.fmod(seed * 1103515245 + 12345, 2147483648); return [s, s / 2147483648] };

# The hour (0-23) from FlightGear's /sim/time/local-time-string ("HH:MM:SS"), or -1.
var hourOf = func(t) {
    # digits by hand: career.nas has its own num(), which shadows the built-in in this namespace
    if (t == nil or size(t) < 2) return -1;
    var a = t[0] - 48; var b = t[1] - 48;
    if (a < 0 or a > 9 or b < 0 or b > 9) return -1;
    return a * 10 + b;
};

# Whether tonight's Bigfoot is the creepy one (the user's pick, "Both"): always in the 3 AM hour
# (sim local time), and otherwise about one hunt in ten after dark. sunRad: /sim/time/sun-angle-rad
# (pi/2 is the horizon; 1.66 is the sun about 5 deg down). Daytime hunts are never creepy.
var creepyTonight = func(hour, sunRad, r, at3, nightChance, halloween = 1) {
    if (!halloween) return 0;
    if (at3 and hour == 3) return 1;
    if (sunRad != nil and sunRad > 1.66 and r < nightChance) return 1;
    return 0;
};

# Sim local month and day from FlightGear's UTC date (/sim/time/utc/*), seconds into the UTC day,
# and /sim/time/local-offset (seconds): [month, day, local seconds into the day].
var DAYS_IN = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
var localDate = func(y, m, d, utcDaySec, offset) {
    var t = utcDaySec + offset;
    var dim = func(mm) { mm == 2 and math.mod(y, 4) == 0 and (math.mod(y, 100) != 0 or math.mod(y, 400) == 0) ? 29 : DAYS_IN[mm - 1] };
    if (t < 0) {
        t += 86400; d -= 1;
        if (d < 1) { m -= 1; if (m < 1) m = 12; d = dim(m); }
    } elsif (t >= 86400) {
        t -= 86400; d += 1;
        if (d > dim(m)) { d = 1; m += 1; if (m > 12) m = 1; }
    }
    return [m, d, t];
};

# Halloween night in sim local time: all of Oct 31, and Nov 1 until 6 AM (the night runs past midnight).
var isHalloween = func(m, d, hour) {
    return (m == 10 and d == 31) or (m == 11 and d == 1 and hour >= 0 and hour < 6);
};

# A distance as a spotter would say it: feet inside half a mile, else tenths of a nautical mile.
var spokenDist = func(m) {
    if (m < 926) return sprintf("%d ft", math.round(m * 3.28084 / 100) * 100);
    return sprintf("%.1f nm", m / 1852);
};

var dot = func(a, b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; };
var mulMV = func(m, v) {
    return [m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2],
            m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2],
            m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2]];
};
# Body to north-east-down, yaw-pitch-roll in degrees (the usual aerospace order).
var dcm = func(yaw, pitch, roll) {
    var cy = math.cos(yaw * D2R);   var sy = math.sin(yaw * D2R);
    var cp = math.cos(pitch * D2R); var sp = math.sin(pitch * D2R);
    var cr = math.cos(roll * D2R);  var sr = math.sin(roll * D2R);
    return [[cy * cp, cy * sp * sr - sy * cr, cy * sp * cr + sy * sr],
            [sy * cp, sy * sp * sr + cy * cr, sy * sp * cr - cy * sr],
            [-sp,     cp * sr,                cp * cr]];
};

# Where the target lands in the picture. The camera is the pilot's eye: the aircraft's heading,
# pitch and roll, then FlightGear's view offsets (its heading offset is positive to the LEFT, as in
# FlightGear's own view code). eye and target: [lat, lon, alt_m]. Returns
#   {range_m, x_deg (right of centre), y_deg (above centre), in_frame, frame_fraction}
# frame_fraction is how much of the picture's height a target sizeM tall fills.
var picture = func(eye, att, offs, hfovDeg, aspectHW, target, sizeM) {
    var t = nedOffset(eye[0], eye[1], eye[2], target[0], target[1], target[2]);
    var rng = math.sqrt(dot(t, t));
    var body = dcm(att[0], att[1], att[2]);
    var cam = dcm(-offs[0], offs[1], offs[2]);
    # camera axes in north-east-down: forward, right, down
    var fwd = mulMV(body, mulMV(cam, [1, 0, 0]));
    var rgt = mulMV(body, mulMV(cam, [0, 1, 0]));
    var dwn = mulMV(body, mulMV(cam, [0, 0, 1]));
    var xc = dot(t, fwd);
    var yc = dot(t, rgt);
    var zc = dot(t, dwn);
    var vfov = 2 * math.atan2(math.tan(hfovDeg / 2 * D2R) * aspectHW, 1) * R2D;
    var res = {range_m: rng, x_deg: nil, y_deg: nil, in_frame: 0, frame_fraction: 0, vfov_deg: vfov};
    if (xc <= 0.5) return res;   # behind the camera, or in the pilot's lap
    res.x_deg = math.atan2(yc, xc) * R2D;
    res.y_deg = -math.atan2(zc, xc) * R2D;
    # the target's height on the image plane, as a share of the picture's height
    var halfV = math.tan(vfov / 2 * D2R);
    res.frame_fraction = (sizeM / xc) / (2 * halfV);
    res.in_frame = absv(res.x_deg) <= hfovDeg / 2 and absv(res.y_deg) <= vfov / 2;
    return res;
};

# Grade a photo. rules: {clear_fraction, blurry_fraction, clear_pay, blurry_pay, centre_bonus}
# pic from picture(); blocked: terrain between the camera and the target.
# Returns {grade, cents, why}. Grades: clear, blurry, speck, not-in-frame, blocked.
var gradePhoto = func(pic, blocked, rules) {
    if (!pic.in_frame) return {grade: "not-in-frame", cents: 0, why: "Bigfoot isn't in the picture"};
    if (blocked) return {grade: "blocked", cents: 0, why: "the ground is in the way"};
    var f = pic.frame_fraction;
    if (f >= rules.clear_fraction) {
        # up to centre_bonus more when he's in the middle third of the picture
        var hv = pic.vfov_deg;
        var off = mx(absv(pic.x_deg) / (hv * 1.5), absv(pic.y_deg) / hv);
        var bonus = off <= 1 / 6 ? rules.centre_bonus : 0;
        return {grade: "clear", cents: cents(rules.clear_pay * (1 + bonus)),
                why: sprintf("he fills %d%% of the picture%s", f * 100, bonus > 0 ? ", dead centre" : "")};
    }
    if (f >= rules.blurry_fraction)
        return {grade: "blurry", cents: cents(rules.blurry_pay),
                why: sprintf("he's only %.1f%% of the picture: get closer or zoom in", f * 100)};
    return {grade: "speck", cents: 0, why: sprintf("he's a speck (%.1f%% of the picture): get closer or zoom in", f * 100)};
};

# --------------------------------------------------------------- JSON (same writer as mga-lessons)

var jstr = func(s) {
    s = s ~ "";
    var out = "";
    for (var i = 0; i < size(s); i += 1) {
        var c = s[i];
        if (c == 34) out ~= "\\\"";
        elsif (c == 92) out ~= "\\\\";
        elsif (c == 10) out ~= "\\n";
        elsif (c < 32) out ~= " ";
        else out ~= chr(c);
    }
    return '"' ~ out ~ '"';
};
var join = func(sep, parts) {
    var out = "";
    forindex (var i; parts) out ~= (i ? sep : "") ~ parts[i];
    return out;
};
var jb = func(b) { return {__json: b ? "true" : "false"}; };
var json = func(v) {
    if (v == nil) return "null";
    if (isvec(v)) {
        var parts = [];
        foreach (var x; v) append(parts, json(x));
        return "[" ~ join(",", parts) ~ "]";
    }
    if (ishash(v)) {
        if (contains(v, "__json")) return v.__json;
        var parts = [];
        foreach (var k; sort(keys(v), cmp)) append(parts, jstr(k) ~ ":" ~ json(v[k]));
        return "{" ~ join(",", parts) ~ "}";
    }
    if (isstr(v)) return jstr(v);
    if (isnum(v)) {
        if (v != v) return "null";
        if (v == int(v) and absv(v) < 1e15) return sprintf("%d", v);
        return sprintf("%.6g", v);
    }
    return "null";
};
