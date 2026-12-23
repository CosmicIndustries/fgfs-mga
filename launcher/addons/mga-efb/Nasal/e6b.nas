# mga-efb: E6B flight calculator maths (fgfs-mga, GPL-2.0-or-later), 2026-12-23.
#
# Pure functions, no property reads, so they can be unit-tested outside FlightGear (tests/efb-e6b-test.nas).
# The same sums a paper E6B or an E6B app does:
#   wind triangle      wind correction angle, heading and groundspeed for a true course, TAS and wind
#   wind components    head/tailwind and crosswind for a course or a runway
#   time, speed, fuel  time en route and fuel for a distance, plus the 14 CFR 91.151 VFR reserve
#   density altitude   from pressure altitude and outside air temperature, with the ISA 1976 atmosphere
#   true airspeed      from calibrated airspeed and the density (no compressibility: fine below about 200 kt)
#   pressure altitude  from the altimeter reading and its setting
# Angles in degrees true, speeds in knots, distances in nautical miles, fuel in US gallons.

var D2R = math.pi / 180;
var R2D = 180 / math.pi;
var norm360 = func(a) { a = math.mod(a, 360); return a < 0 ? a + 360 : a; };
var norm180 = func(a) { a = norm360(a); return a > 180 ? a - 360 : a; };

# Wind triangle. tc: true course; tas: true airspeed; wdir: direction the wind blows FROM; wspd: wind speed.
# Returns {wca (deg, + = right), th (true heading), gs, head (headwind +, tailwind -), cross (from the right +)},
# or nil when the crosswind is stronger than the airspeed (the course can't be held).
var windTriangle = func(tc, tas, wdir, wspd) {
    if (tas == nil or tas <= 0) return nil;
    var wa = (wdir - tc) * D2R;                   # wind angle off the course
    var cross = wspd * math.sin(wa);
    var head = wspd * math.cos(wa);
    if (math.abs(cross) > tas) return nil;
    var wca = math.asin(cross / tas) * R2D;
    var gs = tas * math.cos(wca * D2R) - head;
    return {wca: wca, th: norm360(tc + wca), gs: gs, head: head, cross: cross};
};

# Head/crosswind on a runway (or any heading): {head, cross} with the same signs as above.
var windComponents = func(hdg, wdir, wspd) {
    var wa = (wdir - hdg) * D2R;
    return {head: wspd * math.cos(wa), cross: wspd * math.sin(wa)};
};

# Time and fuel for a distance at a groundspeed and fuel flow. reserveMin: 30 for VFR by day, 45 at night
# (14 CFR 91.151(a)). Returns {hours, fuel, reserve, total} or nil with no groundspeed.
var timeFuel = func(distNm, gs, gph, reserveMin) {
    if (gs == nil or gs <= 0) return nil;
    var h = distNm / gs;
    var fuel = (gph == nil ? 0 : gph) * h;
    var res = (gph == nil ? 0 : gph) * reserveMin / 60;
    return {hours: h, fuel: fuel, reserve: res, total: fuel + res};
};

# ISA 1976 troposphere: pressure ratio at a pressure altitude, standard temperature (C) there.
var L = 0.0019812;            # K per ft
var deltaAt = func(paFt) { return math.pow(1 - 6.8755856e-6 * paFt, 5.2558797); };
var isaTempC = func(paFt) { return 15 - L * paFt; };

# Density altitude (ft) and density ratio sigma from pressure altitude (ft) and OAT (deg C).
var densityAltitude = func(paFt, oatC) {
    var sigma = deltaAt(paFt) * 288.15 / (oatC + 273.15);
    var da = (1 - math.pow(sigma, 0.2349690)) / 6.8755856e-6;
    return {da: da, sigma: sigma, isaDevC: oatC - isaTempC(paFt)};
};

# True airspeed from calibrated airspeed at a density ratio (incompressible).
var tasFromCas = func(cas, sigma) { return (sigma == nil or sigma <= 0) ? nil : cas / math.sqrt(sigma); };

# Pressure altitude from what the altimeter reads and the setting in its window (inHg).
var pressureAltitude = func(indicatedFt, settingInHg) { return indicatedFt + (29.92 - settingInHg) * 1000; };

# hours -> "h:mm"
var hmm = func(h) {
    if (h == nil) return "--";
    var m = int(h * 60 + 0.5);
    return sprintf("%d:%02d", int(m / 60), math.mod(m, 60));
};

# What FROM SIM fills in, and where each value came from (2026-12-23). s holds what the sim says now:
#   airborne (no wheel on the ground), tas, gs (kt), track (deg true), ffSim (gph, all engines),
#   fpCourse (deg true of the flight plan's current or first leg, or nil), rwyHdg / rwyName (the runway the
#   flight started on, or nil), acHdg (deg true), book (nil or {ktas, gph, power} from the fleet table).
# Flying (off the ground and at least 30 kt true) the sim's own airspeed and fuel flow are the answer. Before
# takeoff they are 0, so the book cruise numbers stand in, and the course comes from the flight plan, else
# the runway, never from a ground track that a parked plane doesn't have.
var FLYING_KT = 30;
var chooseInputs = func(s) {
    var book = s.book;
    var flying = (s.airborne and s.tas != nil and s.tas >= FLYING_KT);
    var r = {flying: flying, src: {}};
    if (flying) {
        r.tas = s.tas; r.src.tas = "sim now";
        r.ff = s.ffSim; r.src.ff = "engines now";
    } else {
        if (book != nil and book.ktas != nil and book.ktas > 0) { r.tas = book.ktas; r.src.tas = "book " ~ book.power ~ " cruise"; }
        else { r.tas = 0; r.src.tas = "no book cruise speed: set it"; }
        if (book != nil and book.gph != nil and book.gph > 0) { r.ff = book.gph; r.src.ff = "book " ~ book.power ~ " cruise"; }
        else { r.ff = s.ffSim; r.src.ff = "engines now"; }
    }
    if (s.fpCourse != nil) { r.crs = s.fpCourse; r.src.crs = "flight plan leg"; }
    elsif (flying and s.gs != nil and s.gs >= 20) { r.crs = s.track; r.src.crs = "ground track"; }
    elsif (!flying and s.rwyHdg != nil) { r.crs = s.rwyHdg; r.src.crs = "runway " ~ (s.rwyName or "heading"); }
    else { r.crs = s.acHdg; r.src.crs = "aircraft heading"; }
    r.crs = norm360(r.crs);
    return r;
};
