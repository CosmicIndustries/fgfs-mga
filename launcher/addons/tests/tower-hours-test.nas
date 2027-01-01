# Unit test for mga-tower-hours' clock and hours. Run by tower-hours-test.sh: nasal-run with the
# prelude, the functions cut from mga-tower-hours/addon-main.nas (up to "in the sim"), the cases
# made by tower-hours-cases.py from Python's own time-zone data, then this file.
var n = 0; var bad = 0;
var eq = func(what, got, want) { n += 1; if (got != want) { bad += 1; print("FAIL ", what, ": ", got, " want ", want); } };
foreach (var c; CASES) {
    var l = localTime(c[0], c[1], c[2], c[3], c[4], -5, 1);
    var w = sprintf("%d-%02d-%02d %02d:%02d UTC", c[0], c[1], c[2], c[3], c[4]);
    eq(w ~ " weekday", l[0], c[5]); eq(w ~ " minute", l[1], c[6]); eq(w ~ " offset", l[2], c[7]);
}
var K = TOWERS.KEZM;
# published hours: Mon-Thu 0700-1800, Fri 0800-1200, closed Sat and Sun
eq("Sun noon", isOpen(K, 0, 720), 0);
eq("Mon 0659", isOpen(K, 1, 419), 0);
eq("Mon 0700", isOpen(K, 1, 420), 1);
eq("Thu 1759", isOpen(K, 4, 1079), 1);
eq("Thu 1800", isOpen(K, 4, 1080), 0);
eq("Fri 0759", isOpen(K, 5, 479), 0);
eq("Fri 1159", isOpen(K, 5, 719), 1);
eq("Fri 1200", isOpen(K, 5, 720), 0);
eq("Sat 1000", isOpen(K, 6, 600), 0);
# the user's flight on Thu 31 Dec 2026: landed about 23:00 UTC = 18:00 EST, the minute the tower closes
var l = localTime(2026, 12, 31, 22, 59, -5, 1); eq("Dec 31 22:59 UTC open", isOpen(K, l[0], l[1]), 1);
l = localTime(2026, 12, 31, 23, 0, -5, 1); eq("Dec 31 23:00 UTC closed", isOpen(K, l[0], l[1]), 0);
# summer: Wed 1 Jul 2026 11:00 UTC = 07:00 EDT, open
l = localTime(2026, 7, 1, 11, 0, -5, 1); eq("Jul 1 11:00 UTC open (EDT)", isOpen(K, l[0], l[1]), 1);
l = localTime(2026, 7, 1, 10, 59, -5, 1); eq("Jul 1 10:59 UTC closed (EDT)", isOpen(K, l[0], l[1]), 0);
eq("closed text", find("124.55 is the CTAF", closedText(K)) >= 0, 1);
print(bad ? sprintf("%d of %d checks FAILED", bad, n) : sprintf("all %d checks passed", n));
