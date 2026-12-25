# Unit test for mga-seasons holiday-moon.nas date logic. Run with nasal-run after the prelude and the
# functions cut from holiday-moon.nas (from "var DAYS_IN" up to "var today"); see holiday-moon-test.sh.
var n = 0; var bad = 0;
var eq = func(what, got, want) { n += 1; if (got != want) { bad += 1; print("FAIL ", what, ": ", got, " want ", want); } };
var j = func(l) { var s = ""; foreach (var x; l) s ~= (s == "" ? "" : ",") ~ x; s };
# Easter Sundays (published dates)
foreach (var c; [[2019, 4, 21], [2024, 3, 31], [2025, 4, 20], [2026, 4, 5], [2027, 3, 28], [2038, 4, 25], [2000, 4, 23]]) {
    var e = easter(c[0]); eq("easter " ~ c[0], e[0] * 100 + e[1], c[1] * 100 + c[2]);
}
# Pascha (Orthodox Easter, published dates)
foreach (var c; [[2024, 5, 5], [2025, 4, 20], [2026, 4, 12], [2027, 5, 2], [2030, 4, 28]])
    eq("pascha " ~ c[0], paschaDay(c[0]), dayNum(c[0], c[1], c[2]));
eq("day number epoch", dayNum(1970, 1, 1), 0);
eq("day number span", dayNum(2027, 1, 1) - dayNum(2026, 1, 1), 365);
# the 2026 rows of data/holiday-dates.xml that these checks use
dates = [{y: 2026, m: 3, d: 20, days: 3, kind: "eid-al-fitr", sec: nil},
         {y: 2026, m: 3, d: 20, days: 1, kind: "march-equinox", sec: 53153},
         {y: 2026, m: 11, d: 8, days: 1, kind: "diwali", sec: nil},
         {y: 2026, m: 12, d: 5, days: 8, kind: "hanukkah", sec: nil},
         {y: 2026, m: 12, d: 21, days: 1, kind: "december-solstice", sec: 74999},
         {y: 2026, m: 2, d: 17, days: 1, kind: "lunar-new-year", sec: nil},
         {y: 2026, m: 5, d: 31, days: 1, kind: "vesak", sec: nil}];
var ND = "non-denominational"; var DE = "denominational"; var EST = -5 * 3600;
var H = func(m, d, mode, south = 0, down = 0, off = -18000) j(holidaysFor(2026, m, d, mode, south, down, off));
eq("halloween nd", H(10, 31, ND), "pumpkin");
eq("halloween de", H(10, 31, DE), "pumpkin");
eq("xmas eve nd", H(12, 24, ND), "");
eq("xmas eve de", H(12, 24, DE), "ornament");
eq("julian xmas de", H(1, 7, DE), "ornament");
eq("nye", H(12, 31, ND), "disco-ball");
eq("valentine", H(2, 14, ND), "heart");
eq("st patrick", H(3, 17, ND), "shamrock");
eq("easter nd", H(4, 5, ND), "");
eq("easter de", H(4, 5, DE), "egg");
eq("pascha de", H(4, 12, DE), "red-egg");
eq("solstice nd", H(12, 21, ND), "snowflake");
eq("yule de", H(12, 21, DE), "wreath");
eq("solstice south", H(12, 21, ND, 1), "sunflower");
eq("solstice local date at UTC+9", H(12, 22, ND, 0, 0, 9 * 3600), "snowflake");
eq("equinox and eid de", H(3, 20, DE), "fanous,blossom");
eq("equinox nd", H(3, 20, ND), "blossom");
eq("eid day 3", H(3, 22, DE), "fanous");
eq("eid over", H(3, 23, DE), "");
eq("diwali", H(11, 8, DE), "diya");
eq("lunar new year", H(2, 17, DE), "red-lantern");
eq("vesak", H(5, 31, DE), "lotus");
eq("hanukkah eve, day", H(12, 4, DE, 0, 0), "");
eq("hanukkah eve, night", H(12, 4, DE, 0, 1), "hanukkiah-1");
eq("hanukkah day 1", H(12, 5, DE, 0, 0), "hanukkiah-1");
eq("hanukkah night 2", H(12, 5, DE, 0, 1), "hanukkiah-2");
eq("hanukkah day 8", H(12, 12, DE, 0, 0), "hanukkiah-8");
eq("hanukkah over", H(12, 12, DE, 0, 1), "");
eq("hanukkah nd", H(12, 8, ND, 0, 1), "");
eq("plain day", H(7, 4, DE), "");
eq("pick turns", pick(["a", "b"], 3), "b");
eq("pick none", pick([], 3), "");
var ld = localDate(2027, 1, 1, 3600, -5 * 3600); eq("local nye", ld[0] * 10000 + ld[1] * 100 + ld[2], 20261231);
ld = localDate(2028, 2, 28, 82800, 3 * 3600); eq("leap day", ld[1] * 100 + ld[2], 229);
ld = localDate(2027, 2, 28, 82800, 3 * 3600); eq("no leap day", ld[1] * 100 + ld[2], 301);
print(bad ? "holiday moon: " ~ bad ~ " of " ~ n ~ " FAILED" : "holiday moon: " ~ n ~ " checks passed");
