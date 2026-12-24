# Unit tests for mga-career/Nasal/core.nas. Run with nasal-run (same directory):
#   nasal-run nasal-fg-prelude.nas ../mga-career/Nasal/core.nas career-core-test.nas
# GPL-2.0-or-later.

var checks = 0;
var eq = func(name, got, want, tol = 1e-9) {
    checks += 1;
    var ok = 0;
    if (got == nil or want == nil) ok = (got == nil and want == nil);
    elsif (isstr(got) or isstr(want)) ok = (got ~ "") == (want ~ "");
    else ok = absv(got - want) <= tol;
    if (!ok) die(sprintf("FAIL %s: got %s, want %s", name, got == nil ? "nil" : got ~ "", want == nil ? "nil" : want ~ ""));
};

# money
eq("money thousands", money(123456), "$1,234.56");
eq("money million", money(100000000), "$1,000,000.00");
eq("money small", money(5), "$0.05");
eq("money negative", money(-525000), "-$5,250.00");
eq("money zero", money(0), "$0.00");
eq("cents", cents(52.5), 5250);

# lesson pay
var rule = {base: 200, meets_bonus: 0.25, not_yet_share: 0.5};
eq("meets 100", lessonPay(rule, 100, "meets-standard"), 25000);
eq("meets 92", lessonPay(rule, 92, "meets-standard"), 23000);
eq("not yet 80", lessonPay(rule, 80, "not-yet"), 8000);
eq("incomplete", lessonPay(rule, 90, "incomplete"), 0);
eq("no score", lessonPay(rule, nil, "meets-standard"), 0);
eq("score -1", lessonPay(rule, -1, "not-yet"), 0);

# Hobbs: bill the tenths the meter shows, carry the rest
var b = rentalBill(0.05, 0.36, 175);
eq("hobbs tenths", b.tenths, 3);
eq("hobbs cents", b.cents, 5250);
b = rentalBill(0.36, 0.41, 175);
eq("carry-over tenth", b.tenths, 1);
eq("carry-over cents", b.cents, 1750);
eq("under a tenth", rentalBill(0.31, 0.39, 175).tenths, 0);
eq("exact tenth", rentalBill(0, 0.3, 100).tenths, 3);

# rental rule lookup: narrow words first
var rules = [{name: "Archer", match: ["PA28-181"], rate: 185}, {name: "Warrior", match: ["PA28", "warrior"], rate: 175},
             {name: "Skymaster", match: ["337"], rate: 350}, {name: "C182", match: ["c182", "182"], rate: 225}];
var dflt = {name: "this aircraft", match: [], rate: 200};
eq("archer", rateFor("PA28-181-MGA-trainer", rules, dflt).name, "Archer");
eq("warrior", rateFor("PA28-161-160", rules, dflt).name, "Warrior");
eq("case", rateFor("Warrior-x", rules, dflt).name, "Warrior");
eq("skymaster", rateFor("Cessna337G", rules, dflt).name, "Skymaster");
eq("182", rateFor("c182s", rules, dflt).name, "C182");
eq("default", rateFor("ufo", rules, dflt).name, "this aircraft");
eq("nil id", rateFor(nil, rules, dflt).name, "this aircraft");

# geometry round trip
var p = moveLatLon(32.2, -83.1, 45, 1852);
eq("distance", distM(32.2, -83.1, p[0], p[1]), 1852, 0.01);
eq("bearing", bearingDeg(32.2, -83.1, p[0], p[1]), 45, 1e-6);
eq("bearing west", bearingDeg(32.2, -83.1, 32.2, -83.2), 270, 1e-6);

# the picture
var eye = [32.2, -83.1, 100];
var ahead = moveLatLon(32.2, -83.1, 0, 100);
var vf = func(h, a) { return 2 * math.atan2(math.tan(h / 2 * D2R) * a, 1) * R2D; };
var pic = picture(eye, [0, 0, 0], [0, 0, 0], 55, 0.75, [ahead[0], ahead[1], 100], 2.7);
eq("ahead in frame", pic.in_frame, 1);
eq("ahead x", pic.x_deg, 0, 1e-6);
eq("ahead y", pic.y_deg, 0, 1e-6);
eq("ahead range", pic.range_m, 100, 1e-6);
eq("vfov", pic.vfov_deg, vf(55, 0.75), 1e-9);
eq("ahead fraction", pic.frame_fraction, (2.7 / 100) / (2 * math.tan(vf(55, 0.75) / 2 * D2R)), 1e-9);
# facing east: the target to the north is off the left edge
pic = picture(eye, [90, 0, 0], [0, 0, 0], 55, 0.75, [ahead[0], ahead[1], 100], 2.7);
eq("beside not in frame", pic.in_frame, 0);
# looking 30 deg left (FlightGear's heading offset is positive left): north is 30 deg right
pic = picture(eye, [0, 0, 0], [30, 0, 0], 55, 0.75, [ahead[0], ahead[1], 100], 2.7);
eq("look left x", pic.x_deg, 30, 1e-6);
eq("look left in frame", pic.in_frame, 0);   # 30 > 27.5, just outside
pic = picture(eye, [0, 0, 0], [20, 0, 0], 55, 0.75, [ahead[0], ahead[1], 100], 2.7);
eq("look left 20 in frame", pic.in_frame, 1);
# below: 100 m ahead and 100 m down is 45 deg below the nose
pic = picture(eye, [0, 0, 0], [0, 0, 0], 55, 0.75, [ahead[0], ahead[1], 0], 2.7);
eq("below y", pic.y_deg, -45, 1e-6);
eq("below not in frame", pic.in_frame, 0);
pic = picture(eye, [0, -45, 0], [0, 0, 0], 55, 0.75, [ahead[0], ahead[1], 0], 2.7);
eq("nose down 45 centres it", pic.y_deg, 0, 1e-6);
eq("nose down in frame", pic.in_frame, 1);
# banked 90 right: a target 10 deg right of the nose shows 10 deg up in the picture
var right = moveLatLon(32.2, -83.1, 10, 100);
pic = picture(eye, [0, 0, 90], [0, 0, 0], 55, 0.75, [right[0], right[1], 100], 2.7);
eq("bank up", pic.y_deg, 10, 1e-6);
eq("bank x", pic.x_deg, 0, 1e-6);
# behind
var behind = moveLatLon(32.2, -83.1, 180, 100);
pic = picture(eye, [0, 0, 0], [0, 0, 0], 55, 0.75, [behind[0], behind[1], 100], 2.7);
eq("behind", pic.in_frame, 0);
eq("behind fraction", pic.frame_fraction, 0);

# grading
var gr = {clear_fraction: 0.04, blurry_fraction: 0.015, clear_pay: 1500, blurry_pay: 250, centre_bonus: 0.2};
var mk = func(f, x, y) { return {in_frame: 1, frame_fraction: f, x_deg: x, y_deg: y, vfov_deg: 30, range_m: 100}; };
eq("clear centred", gradePhoto(mk(0.05, 0, 0), 0, gr).cents, 180000);
eq("clear centred grade", gradePhoto(mk(0.05, 0, 0), 0, gr).grade, "clear");
eq("clear off-centre", gradePhoto(mk(0.05, 10, 0), 0, gr).cents, 150000);
eq("clear at the threshold", gradePhoto(mk(0.04, 0, 0), 0, gr).grade, "clear");
eq("blurry", gradePhoto(mk(0.02, 0, 0), 0, gr).grade, "blurry");
eq("blurry pay", gradePhoto(mk(0.02, 0, 0), 0, gr).cents, 25000);
eq("speck", gradePhoto(mk(0.01, 0, 0), 0, gr).grade, "speck");
eq("speck pays nothing", gradePhoto(mk(0.01, 0, 0), 0, gr).cents, 0);
eq("blocked", gradePhoto(mk(0.05, 0, 0), 1, gr).grade, "blocked");
var out = mk(0.05, 0, 0); out.in_frame = 0;
eq("not in frame", gradePhoto(out, 0, gr).grade, "not-in-frame");

# clock positions and spoken distances
eq("clock ahead", clockOf(90, 90), 12);
eq("clock right wing", clockOf(180, 90), 3);
eq("clock behind", clockOf(0, 180), 6);
eq("clock left", clockOf(350, 80), 9);
eq("clock 1", clockOf(20, 0), 1);
eq("clock wrap 11", clockOf(345, 10), 11);
eq("paved pa_", pavedName("pa_tz_one_a"), 1);
eq("paved pc_", pavedName("pc_centerline"), 1);
eq("paved apron", pavedName("Asphalt"), 1);
eq("paved concrete", pavedName("ConcreteApron"), 1);
eq("not paved grass", pavedName("Grass"), 0);
eq("not paved airport", pavedName("Airport"), 0);
eq("not paved nil", pavedName(nil), 0);
var bs = besideRunway(0, 30, 12, 20, 45);
eq("beside right", bs[1], 27, 1e-9);
eq("beside ahead", bs[0], 27 / math.tan(20 * D2R), 1e-9);
bs = besideRunway(20, 30, 12, 20, 45);
eq("beside min ahead", bs[0], 45);
eq("beside right of center offset", bs[1], 7, 1e-9);
eq("clock near 12", clockOf(8, 355), 12);
eq("feet", spokenDist(80), "300 ft");
eq("feet 600", spokenDist(183), "600 ft");
eq("nm", spokenDist(1852 * 1.24), "1.2 nm");

# start tips, with the rare patch note
eq("tip first", startTip(0), START_TIPS[0]);
eq("tip last normal", startTip(0.9), START_TIPS[size(START_TIPS) - 1]);
eq("tip creepy note", startTip(0.95), "Patch notes: removed creepy Bigfoot.");
eq("tip just under", startTip(11 / 12 - 1e-6), START_TIPS[size(START_TIPS) - 1]);

# the creepy Bigfoot's nights
eq("hour of", hourOf("03:12:44"), 3);
eq("hour of bad", hourOf(nil), -1);
eq("creepy at 3 am, daylight", creepyTonight(3, 0.5, 0.99, 1, 0.1), 1);
eq("not creepy 3 am when off", creepyTonight(3, 0.5, 0.99, 0, 0.1), 0);
eq("creepy rare night", creepyTonight(22, 1.9, 0.05, 1, 0.1), 1);
eq("not creepy most nights", creepyTonight(22, 1.9, 0.5, 1, 0.1), 0);
eq("never creepy by day", creepyTonight(14, 0.6, 0.0, 1, 0.1), 0);
eq("not creepy 3 am off Halloween", creepyTonight(3, 0.5, 0.99, 1, 0.1, 0), 0);
eq("not creepy rare night off Halloween", creepyTonight(22, 1.9, 0.0, 1, 0.1, 0), 0);
eq("halloween oct 31", isHalloween(10, 31, 20), 1);
eq("halloween nov 1 3 am", isHalloween(11, 1, 3), 1);
eq("not halloween nov 1 noon", isHalloween(11, 1, 12), 0);
eq("not halloween oct 30", isHalloween(10, 30, 23), 0);
var ld1 = localDate(2026, 11, 1, 3 * 3600, -5 * 3600);
eq("local date back over a month", ld1[0] * 100 + ld1[1], 1031);
var ld2 = localDate(2026, 12, 31, 23 * 3600, 2 * 3600);
eq("local date forward over a year", ld2[0] * 100 + ld2[1], 101);
var ld3 = localDate(2028, 3, 1, 3600, -2 * 3600);
eq("local date leap year", ld3[0] * 100 + ld3[1], 229);

# JSON
eq("json", json({b: jb(1), a: [1, 2.5, "x\"y"], n: nil}), '{"a":[1,2.5,"x\"y"],"b":true,"n":null}');

print(sprintf("career core: %d checks passed", checks));
