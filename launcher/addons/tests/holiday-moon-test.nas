# Unit test for mga-seasons holiday-moon.nas date logic (run with nasal-run after the prelude and
# the functions cut from holiday-moon.nas: lines from "var DAYS_IN" to the end of holidayFor).
var n = 0; var bad = 0;
var eq = func(what, got, want) { n += 1; if (got != want) { bad += 1; print("FAIL ", what, ": ", got, " want ", want); } };
# Easter Sundays (published dates)
foreach (var c; [[2019, 4, 21], [2024, 3, 31], [2025, 4, 20], [2026, 4, 5], [2027, 3, 28], [2038, 4, 25], [2000, 4, 23]]) {
    var e = easter(c[0]); eq("easter " ~ c[0], e[0] * 100 + e[1], c[1] * 100 + c[2]);
}
eq("halloween", holidayFor(2026, 10, 31), "pumpkin");
eq("xmas eve", holidayFor(2026, 12, 24), "ornament");
eq("xmas", holidayFor(2026, 12, 25), "ornament");
eq("boxing day", holidayFor(2026, 12, 26), "");
eq("nye", holidayFor(2026, 12, 31), "disco-ball");
eq("new year", holidayFor(2027, 1, 1), "disco-ball");
eq("valentine", holidayFor(2027, 2, 14), "heart");
eq("st patrick", holidayFor(2027, 3, 17), "shamrock");
eq("easter 2027", holidayFor(2027, 3, 28), "egg");
eq("day after easter", holidayFor(2027, 3, 29), "");
eq("plain day", holidayFor(2027, 7, 4), "");
# local date: 01:00 UTC Jan 1 at UTC-5 is still Dec 31 the year before
var ld = localDate(2027, 1, 1, 3600, -5 * 3600); eq("local nye", ld[0] * 10000 + ld[1] * 100 + ld[2], 20261231);
ld = localDate(2028, 2, 28, 82800, 3 * 3600); eq("leap day", ld[1] * 100 + ld[2], 229);
ld = localDate(2027, 2, 28, 82800, 3 * 3600); eq("no leap day", ld[1] * 100 + ld[2], 301);
print(bad ? "holiday moon: " ~ bad ~ " of " ~ n ~ " FAILED" : "holiday moon: " ~ n ~ " checks passed");
