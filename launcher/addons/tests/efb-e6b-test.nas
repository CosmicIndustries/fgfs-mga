# Unit tests for mga-efb/Nasal/e6b.nas. Run with nasal-run:
#   nasal-run nasal-fg-prelude.nas ../mga-efb/Nasal/e6b.nas efb-e6b-test.nas
# Expected values are worked by hand with the textbook formulas (and match a paper E6B to its reading).
# GPL-2.0-or-later.
var fails = 0; var checks = 0;
var near = func(name, got, want, tol) {
    checks += 1;
    if (got == nil or math.abs(got - want) > tol) { fails += 1; print("FAIL ", name, ": got ", got == nil ? "nil" : got, ", want ", want); }
};
var yes = func(name, c) { checks += 1; if (!c) { fails += 1; print("FAIL ", name); } };

# no wind: heading = course, GS = TAS
var w = windTriangle(90, 110, 0, 0);
near("calm WCA", w.wca, 0, 1e-9); near("calm GS", w.gs, 110, 1e-9);
# straight headwind and tailwind
near("headwind GS", windTriangle(360, 100, 360, 20).gs, 80, 1e-6);
near("tailwind GS", windTriangle(360, 100, 180, 20).gs, 120, 1e-6);
# 20 kt direct crosswind from the right at 100 kt TAS: WCA = asin(0.2) = 11.54 deg right, GS = 100 cos(11.54) = 97.98
var x = windTriangle(0, 100, 90, 20);
near("crosswind WCA", x.wca, 11.537, 0.01); near("crosswind heading", x.th, 11.537, 0.01); near("crosswind GS", x.gs, 97.980, 0.01);
near("crosswind component", x.cross, 20, 1e-6); near("no headwind", x.head, 0, 1e-6);
# from the left: correction to the left, heading wraps below 360
var l = windTriangle(0, 100, 270, 20);
near("left WCA", l.wca, -11.537, 0.01); near("left heading wraps", l.th, 348.463, 0.01);
# textbook: course 090, TAS 120, wind 030 at 25 -> wind angle -60: cross -21.65, head 12.5, WCA -10.40, GS 105.53
var t = windTriangle(90, 120, 30, 25);
near("textbook WCA", t.wca, -10.397, 0.01); near("textbook GS", t.gs, 105.53, 0.02); near("textbook heading", t.th, 79.603, 0.01);
yes("impossible crosswind", windTriangle(0, 30, 90, 40) == nil);
# runway components: runway 020, wind 070 at 20 -> 50 deg off: head 12.86, cross 15.32 from the right
var c = windComponents(20, 70, 20);
near("runway head", c.head, 12.856, 0.01); near("runway cross", c.cross, 15.321, 0.01);
# time and fuel: 39.2 NM at 105 kt, 8.5 gph, 30 min reserve
var f = timeFuel(39.2, 105, 8.5, 30);
near("ETE h", f.hours, 0.37333, 1e-4); near("fuel", f.fuel, 3.1733, 1e-3); near("reserve", f.reserve, 4.25, 1e-9); near("total", f.total, 7.4233, 1e-3);
yes("no GS -> nil", timeFuel(10, 0, 8, 30) == nil);
yes("hmm", hmm(0.37333) == "0:22" and hmm(1.5) == "1:30");
# ISA: at standard temperature density altitude = pressure altitude, sigma at sea level = 1
var s = densityAltitude(0, 15);
near("ISA SL DA", s.da, 0, 1); near("ISA SL sigma", s.sigma, 1, 1e-6);
var s5 = densityAltitude(5000, isaTempC(5000));
near("ISA 5000 DA", s5.da, 5000, 2); near("ISA 5000 sigma", s5.sigma, 0.8617, 0.0005);
# hot day: PA 1,000 ft, 35 C: 3,490 ft (checked against the ISA density found by bisection; the 120 ft/C rule of thumb says 3,600)
var h = densityAltitude(1000, 35);
near("hot day DA", h.da, 3490, 5); near("hot day ISA dev", h.isaDevC, 21.98, 0.01);
# TAS: 100 KCAS at 8,000 ft ISA (sigma 0.7860) -> 112.8 KTAS
near("TAS from CAS", tasFromCas(100, densityAltitude(8000, isaTempC(8000)).sigma), 112.8, 0.2);
# pressure altitude: 1,300 ft indicated with 30.12 set -> 1,100 ft
near("pressure altitude", pressureAltitude(1300, 30.12), 1100, 1e-6);

# FROM SIM before takeoff (the board check of 2026-12-23: Archer on the ground at KEZM gave TAS 0, course 298
# from a parked plane's drift, and only the crosswind warning): book cruise numbers, course from the runway.
var book = {ktas: 125, gph: 11.0, power: "75%"};
var g = chooseInputs({airborne: 0, tas: 0.2, gs: 0.1, track: 298, ffSim: 0.0, fpCourse: nil, rwyHdg: 193.4, rwyName: "20", acHdg: 192.8, book: book});
yes("ground: not flying", !g.flying);
near("ground: book TAS", g.tas, 125, 1e-9); yes("ground: TAS source", g.src.tas == "book 75% cruise");
near("ground: book fuel flow", g.ff, 11.0, 1e-9); yes("ground: fuel source", g.src.ff == "book 75% cruise");
near("ground: runway course", g.crs, 193.4, 1e-9); yes("ground: course source", g.src.crs == "runway 20");
# the 3 kt wind that made the warning fire now gives an answer
var gw = windTriangle(g.crs, g.tas, 270, 3);
yes("ground: wind triangle solves", gw != nil); near("ground: GS", gw.gs, 124.3, 0.2);
# a flight plan beats the runway
var p = chooseInputs({airborne: 0, tas: 0, gs: 0, track: 0, ffSim: 0, fpCourse: 341, rwyHdg: 193, rwyName: "20", acHdg: 193, book: book});
near("plan course", p.crs, 341, 1e-9); yes("plan source", p.src.crs == "flight plan leg");
# no book numbers: TAS stays 0 and says so, fuel flow from the engines, course from the heading
var n = chooseInputs({airborne: 0, tas: 0, gs: 0, track: 10, ffSim: 1.2, fpCourse: nil, rwyHdg: nil, rwyName: nil, acHdg: -10, book: nil});
near("no book TAS", n.tas, 0, 1e-9); yes("no book TAS source", n.src.tas == "no book cruise speed: set it");
near("no book fuel", n.ff, 1.2, 1e-9); near("heading course wraps", n.crs, 350, 1e-9); yes("heading source", n.src.crs == "aircraft heading");
# flying: the sim's own numbers and the ground track
var f2 = chooseInputs({airborne: 1, tas: 118, gs: 110, track: 87, ffSim: 9.6, fpCourse: nil, rwyHdg: 193, rwyName: "20", acHdg: 80, book: book});
yes("flying", f2.flying); near("flying TAS", f2.tas, 118, 1e-9); near("flying fuel", f2.ff, 9.6, 1e-9);
near("flying track", f2.crs, 87, 1e-9); yes("flying sources", f2.src.tas == "sim now" and f2.src.crs == "ground track");
# a slow taxi with the wheels up is not flying (TAS under 30 kt): book numbers again
yes("slow is not flying", !chooseInputs({airborne: 1, tas: 12, gs: 12, track: 0, ffSim: 3, fpCourse: nil, rwyHdg: nil, rwyName: nil, acHdg: 0, book: book}).flying);

print("efb-e6b-test: ", checks, " checks, ", fails, " failed");
if (fails) die("efb-e6b-test failed");
