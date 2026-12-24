# mga-career: the In-game Revenue Service. A game, not tax advice, and not the real IRS: it runs
# the real rules for a self-employed pilot so that career mode carries the real paperwork. GPL-2.0-
# or-later (fgfs-mga).
#
# Your career is a sole proprietorship (Schedule C): lesson and mission pay is income, aircraft
# rental is a cost, a hangar you buy is depreciated over 39 years (the house is personal). From the
# profit come self-employment tax, federal income tax (standard deduction, the 20% qualified
# business income deduction) and Georgia's flat tax. Estimated tax is due four times a year (Apr 15,
# Jun 15, Sep 15, Jan 15) when you'd owe $1,000 or more; a late or short payment costs interest at
# the IRS underpayment rate until it's paid. After the year ends you file the return: what's left is
# billed, or refunded, with any underpayment penalty. Farm flying fuel gets the Form 4136 credit
# once farm jobs exist (gallons recorded with farm=1 on a job's ledger line).
#
# The rules are in data/tax-rules.xml with their sources. Dates are your computer's (as the ledger's).
# State in career.xml under tax/: y<YEAR>/period[0..3] (profit in each estimated-tax period),
# payments, farm gallons, filed; assets/hangar.

var INCOME = {lesson: 1, mission: 1, job: 1};
var COSTS = {rental: 1, fuel: 1, maintenance: 1, insurance: 1, fee: 1};
var rulesCache = {};

var taxRules = func(year) {
    if (contains(rulesCache, year)) return rulesCache[year];
    # read_properties needs a node in the global tree (a detached node's path is the root)
    careerN.removeChild("tax-rules");
    var n = careerN.getNode("tax-rules", 1);
    io.read_properties(basePath ~ "/data/tax-rules.xml", n);
    var best = nil;
    foreach (var y; n.getChildren("year")) {
        var id = y.getValue("id");
        if (id <= year and (best == nil or id > best.getValue("id"))) best = y;
        if (best == nil) best = y;
    }
    var T = {year: best.getValue("id"), asked: year, brackets: []};
    foreach (var b; best.getChildren("bracket")) append(T.brackets, [b.getValue("over"), b.getValue("rate")]);
    foreach (var k; ["standard-deduction", "se-factor", "ss-rate", "ss-wage-base", "medicare-rate", "se-minimum",
                     "qbi-rate", "estimate-minimum", "underpayment-rate", "ga-rate", "ga-standard-deduction",
                     "avgas-farm-credit", "jet-farm-credit", "building-years"]) {
        var h = ""; foreach (var c; split("-", k)) h ~= (h == "" ? "" : "_") ~ c;
        T[h] = best.getValue(k);
    }
    rulesCache[year] = T;
    return T;
};

# today as [year, month, day, day number]; tests set /sim/mga-career/test-date "YYYY-MM-DD"
var today = func {
    var t = getprop("/sim/mga-career/test-date");
    var y = 0; var m = 0; var d = 0;
    if (t != nil and size(t) >= 10) {
        y = intOf(substr(t, 0, 4)); m = intOf(substr(t, 5, 2)); d = intOf(substr(t, 8, 2));
    } else {
        y = getprop("/sim/time/real/year"); m = getprop("/sim/time/real/month"); d = getprop("/sim/time/real/day");
    }
    return [y, m, d, dayNumber(y, m, d)];
};

var yearN = func(y) { stateN.getNode("tax/y" ~ y, 1) };

# Called for every ledger line (career.nas post()).
var record = func(kind, c, extra) {
    var t = today();
    var yn = yearN(t[0]);
    var p = yn.getNode("period[" ~ periodOf(t[1]) ~ "]", 1);
    if (contains(INCOME, kind)) {
        p.setValue("income-cents", (p.getValue("income-cents") or 0) + c);
        if (extra != nil and contains(extra, "farm_avgas_gal")) yn.setValue("farm-avgas-gal", (yn.getValue("farm-avgas-gal") or 0) + extra.farm_avgas_gal);
        if (extra != nil and contains(extra, "farm_jet_gal")) yn.setValue("farm-jet-gal", (yn.getValue("farm-jet-gal") or 0) + extra.farm_jet_gal);
    } elsif (contains(COSTS, kind)) {
        p.setValue("cost-cents", (p.getValue("cost-cents") or 0) - c);   # c is negative
    } elsif (kind == "purchase" and extra != nil and contains(extra, "goal") and extra.goal == "hangar") {
        var a = stateN.getNode("tax/assets/hangar", 1);
        a.setValue("basis-cents", -c); a.setValue("year", t[0]); a.setValue("month", t[1]);
    } elsif (kind == "tax-estimate") {
        var pay = yn.getNode("payments", 1);
        var e = pay.getChild("payment", size(pay.getChildren("payment")), 1);
        e.setValue("day", t[3]); e.setValue("cents", -c);
    }
};

var periodProfit = func(y) {       # dollars, per period, after costs
    var out = [];
    for (var k = 0; k < 4; k += 1) {
        var p = yearN(y).getNode("period[" ~ k ~ "]", 1);
        append(out, ((p.getValue("income-cents") or 0) - (p.getValue("cost-cents") or 0)) / 100);
    }
    return out;
};
var depreciationFor = func(y, T) {
    var a = stateN.getNode("tax/assets/hangar");
    if (a == nil or a.getValue("basis-cents") == nil) return 0;
    return buildingDepreciation(a.getValue("basis-cents") / 100, T.building_years, a.getValue("year"), a.getValue("month"), y);
};
var paymentsFor = func(y) {
    var out = [];
    foreach (var e; yearN(y).getNode("payments", 1).getChildren("payment")) append(out, [e.getValue("day"), e.getValue("cents") / 100]);
    return out;
};
var paidFor = func(y) { var s = 0; foreach (var p; paymentsFor(y)) s += p[1]; return s; };
var priorTax = func(y) { yearN(y - 1).getValue("filed") ? yearN(y - 1).getValue("federal-tax") : nil };

# Where the year stands: totals, tax if the year ended today, and the next installment.
var standing = func {
    var t = today();
    var y = t[0];
    var T = taxRules(y);
    var pp = periodProfit(y);
    var ytd = []; var s = 0;
    foreach (var v; pp) { s += v; append(ytd, s); }
    var dep = depreciationFor(y, T);
    var g = yearN(y);
    var r = taxReturn(T, s, dep, g.getValue("farm-avgas-gal") or 0, g.getValue("farm-jet-gal") or 0);
    # installments so far, from profit through the periods that have ended (later ones as they stand)
    var req = requiredInstallments(T, ytd, r.federal, priorTax(y));
    var due = installmentDays(y);
    var k = 0;
    while (k < 3 and t[3] > due[k]) k += 1;
    var cumReq = 0; for (var i = 0; i <= k; i += 1) cumReq += req[i];
    var owed = maxv(0, cumReq - paidFor(y));
    # last year's January installment, if this is early in the year and it's still open
    if (t[1] == 1 and t[2] <= 15) {
        var y0 = y - 1;
        var T0 = taxRules(y0);
        var pp0 = periodProfit(y0); var ytd0 = []; var s0 = 0;
        foreach (var v; pp0) { s0 += v; append(ytd0, s0); }
        var r0 = taxReturn(T0, s0, depreciationFor(y0, T0));
        var req0 = requiredInstallments(T0, ytd0, r0.federal, priorTax(y0));
        var o0 = maxv(0, req0[0] + req0[1] + req0[2] + req0[3] - paidFor(y0));
        if (o0 > 0) return {year: y, rules: T, ret: r, due_year: y0, due_day: installmentDays(y0)[3], owed: o0, dep: dep, profit: s};
    }
    return {year: y, rules: T, ret: r, due_year: y, due_day: due[k], owed: owed, dep: dep, profit: s};
};

var dateText = func(day) {      # day number -> "Jan 15, 2027"
    var z = day + 719468;
    var era = math.floor(z / 146097);
    var doe = z - era * 146097;
    var yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365);
    var y = yoe + era * 400;
    var doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100));
    var mp = math.floor((5 * doy + 2) / 153);
    var d = doy - math.floor((153 * mp + 2) / 5) + 1;
    var m = mp < 10 ? mp + 3 : mp - 9;
    if (m <= 2) y += 1;
    var MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    return sprintf("%s %d, %d", MON[m - 1], d, y);
};
var usd = func(d) { money(int(d * 100 + (d >= 0 ? 0.5 : -0.5))) };

var irsStatus = func {
    var s = standing();
    var r = s.ret;
    var msg = sprintf("In-game Revenue Service, %d so far: profit %s%s. Tax if the year ended today: federal %s (self-employment %s, income %s), Georgia %s.",
        s.year, usd(s.profit), s.dep > 0 ? sprintf(" (less %s hangar depreciation)", usd(s.dep)) : "",
        usd(r.federal), usd(r.se), usd(r.income_tax), usd(r.georgia));
    if (s.owed >= 1) msg ~= sprintf(" Estimated tax due: %s by %s (Career > Pay estimated tax).", usd(s.owed), dateText(s.due_day));
    else msg ~= " No estimated tax due now.";
    if (s.rules.year != s.year) msg ~= sprintf(" (Using %d's rules; %d's aren't in yet.)", s.rules.year, s.year);
    tell(msg, 14);
    return s;
};

var payEstimate = func {
    if (!enabled()) { tell("Start your career first (Career menu)."); return; }
    var s = standing();
    if (s.owed < 1) { tell("No estimated tax due right now. " ~ dateText(s.due_day) ~ " is the next due date."); return; }
    var c = int(s.owed * 100 + 0.5);
    var t = today();
    # a January payment for last year's fourth installment goes to last year
    if (s.due_year != s.year) {
        post("tax-estimate", -c, sprintf("Estimated tax for %d, fourth installment", s.due_year), {tax_year: s.due_year});
    } else {
        post("tax-estimate", -c, sprintf("Estimated tax for %d, due %s", s.year, dateText(s.due_day)), {tax_year: s.year});
    }
    tell(sprintf("Paid %s estimated tax to the In-game Revenue Service. Balance %s", usd(s.owed), money(balance())), 8);
};

# File the return for the year before this one (any time from Jan 1; the penalty runs to Apr 15).
var fileReturn = func {
    if (!enabled()) { tell("Start your career first (Career menu)."); return; }
    var t = today();
    var y = t[0] - 1;
    var g = yearN(y);
    if (g.getValue("filed")) { tell(sprintf("Your %d return is already filed.", y)); return; }
    var T = taxRules(y);
    var pp = periodProfit(y); var ytd = []; var s = 0;
    foreach (var v; pp) { s += v; append(ytd, s); }
    var dep = depreciationFor(y, T);
    var r = taxReturn(T, s, dep, g.getValue("farm-avgas-gal") or 0, g.getValue("farm-jet-gal") or 0);
    var req = requiredInstallments(T, ytd, r.federal, priorTax(y));
    var fileDay = minv(t[3], dayNumber(y + 1, 4, 15));
    var pen = estimatePenalty(req, installmentDays(y), paymentsFor(y), fileDay, T.underpayment_rate);
    var paid = paidFor(y);
    var bal = r.federal - paid;            # positive: owe; negative: refund
    if (math.abs(bal) >= 0.005)
        post("tax-federal", -int(bal * 100 + (bal >= 0 ? 0.5 : -0.5)),
             sprintf("%d federal return: tax %s, estimates paid %s", y, usd(r.federal), usd(paid)), {tax_year: y});
    if (pen >= 0.5) post("tax-penalty", -int(pen * 100 + 0.5), sprintf("%d estimated tax underpayment penalty", y), {tax_year: y});
    if (r.georgia >= 0.5) post("tax-state", -int(r.georgia * 100 + 0.5), sprintf("%d Georgia return", y), {tax_year: y});
    g.setBoolValue("filed", 1);
    g.setValue("federal-tax", r.federal);
    g.setValue("georgia-tax", r.georgia);
    saveState();
    tell(sprintf("Filed your %d return with the In-game Revenue Service: profit %s, federal tax %s, estimates paid %s, so you %s %s%s; Georgia %s. Balance %s",
        y, usd(s - dep), usd(r.federal), usd(paid), bal >= 0 ? "owe" : "get back", usd(math.abs(bal)),
        pen >= 0.5 ? sprintf(", plus a %s underpayment penalty", usd(pen)) : "", usd(r.georgia), money(balance())), 14);
};

# a reminder when the career starts: an installment due within 14 days, or a return to file
var remind = func {
    var t = today();
    var s = standing();
    if (s.owed >= 1 and s.due_day - t[3] <= 14 and s.due_day >= t[3])
        tell(sprintf("In-game Revenue Service: %s estimated tax is due %s (Career > Pay estimated tax).", usd(s.owed), dateText(s.due_day)), 10);
    elsif (s.owed >= 1 and s.due_day < t[3])
        tell(sprintf("In-game Revenue Service: %s estimated tax was due %s; interest runs until it's paid.", usd(s.owed), dateText(s.due_day)), 10);
    var last = yearN(t[0] - 1);
    if (!last.getValue("filed") and size(last.getChildren("period")))
        tell(sprintf("In-game Revenue Service: your %d return is ready to file (Career > File last year's tax return); it's due %s.", t[0] - 1, dateText(dayNumber(t[0], 4, 15))), 10);
};
