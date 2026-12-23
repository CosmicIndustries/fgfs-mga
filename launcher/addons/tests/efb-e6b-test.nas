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

print("efb-e6b-test: ", checks, " checks, ", fails, " failed");
if (fails) die("efb-e6b-test failed");
