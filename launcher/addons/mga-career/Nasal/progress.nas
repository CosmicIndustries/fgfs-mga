# mga-career: missions open in order (career mode only). The user, Dec 26 2026: "career mode should be sepequential".
# GPL-2.0-or-later.
#
# With the career on, each mission opens when the one before it is done:
#   1. lesson   a graded lesson that pays (mga-lessons; any lesson)
#   2. bigfoot  a clear Bigfoot photo
#   3. fishway  the fish passage survey at Juliette Dam, all five spots
#   4. release  a sterile fly release block billed in full
#   5. ag       an ag job billed in full (ag work runs March to November, as in data/ag-jobs.xml)
# Taxes, rental, the hangar and the house are not steps: they run alongside. With the career off (free flight),
# in the test career (--career-test) or with /sim/mga-career/all-open set, everything is open, so board checks and
# tests work as before. The same order is in tools/fgfs-mga-career (the career launcher); test-career.sh checks
# the two match. Progress is kept in career.xml under progress/, and an existing career's ledger and mission
# lines fill it in the first time (so nothing already done has to be done again).

var ORDER = [
    {id: "lesson",  title: "a paid lesson (Career window: any graded lesson)"},
    {id: "bigfoot", title: "the Bigfoot photo hunt (a clear photo)"},
    {id: "fishway", title: "the fish passage survey at Juliette Dam"},
    {id: "release", title: "a sterile fly release job"},
    {id: "ag",      title: "an ag spraying job"},
];
var progN = stateN.getNode("progress", 1);

var stepDone = func(id) { return progN.getValue(id) ? 1 : 0; };
var allOpen = func {
    return !enabled() or profileName() == "test" or getprop("/sim/mga-career/all-open") ? 1 : 0;
};
var nextStep = func {
    foreach (var s; ORDER) if (!stepDone(s.id)) return s;
    return nil;
};
# 1 if mission id may start now; otherwise says what comes first and returns 0
var gate = func(id) {
    if (allOpen()) return 1;
    foreach (var s; ORDER) {
        if (s.id == id) return 1;
        if (!stepDone(s.id)) {
            tell("Career missions open in order. Next up: " ~ s.title ~ ". The career launcher (fgfs-mga career) shows the path.", 10);
            return 0;
        }
    }
    return 1;
};
var markStep = func(id) {
    if (stepDone(id)) return;
    progN.setBoolValue(id, 1);
    saveState();
    var n = nextStep();
    if (enabled()) later(9, func tell(n == nil ? "Every career mission is open now." : "Career: next up, " ~ n.title ~ ".", 8));
};

# what a ledger line finishes
var stepOfLine = func(kind, extra) {
    if (kind == "lesson") return "lesson";
    if (kind == "mission" and extra != nil and contains(extra, "mission") and extra.mission == "bigfoot-photo-hunt"
        and contains(extra, "grade") and extra.grade == "clear") return "bigfoot";
    if (kind == "job" and extra != nil) {
        if (contains(extra, "flies_released") and contains(extra, "sq_mi_billed") and extra.sq_mi_billed >= extra.block_sq_mi) return "release";
        if (contains(extra, "acres_billed") and extra.acres_billed >= extra.field_acres) return "ag";
    }
    return nil;
};

# fill progress from an existing career's files (substring checks: the lines are this add-on's own JSON)
var backfill = func {
    if (progN.getValue("filled")) return;
    var read = func(name) {
        var out = [];
        var e = [];
        call(func { foreach (var l; split("\n", io.readfile(exportDir() ~ "/" ~ name))) if (size(l)) append(out, l); }, [], nil, nil, e);
        return out;
    };
    var has = func(l, s) { return find(s, l) >= 0; };
    foreach (var l; read("ledger.jsonl")) {
        if (has(l, "\"kind\":\"lesson\"")) progN.setBoolValue("lesson", 1);
        if (has(l, "\"kind\":\"mission\"") and has(l, "\"mission\":\"bigfoot-photo-hunt\"") and has(l, "\"grade\":\"clear\"")) progN.setBoolValue("bigfoot", 1);
    }
    foreach (var l; read("missions.jsonl"))
        if (has(l, "\"mission\":\"fish-passage-survey\"") and has(l, "\"outcome\":\"all five photographed\"")) progN.setBoolValue("fishway", 1);
    if (stateN.getValue("fishway-surveyed")) progN.setBoolValue("fishway", 1);
    # jobs: billed in full means the billed amount equals the block or field (numbers compared from the line)
    var field = func(l, key) {
        var i = find("\"" ~ key ~ "\":", l);
        if (i < 0) return nil;
        var j = i + size(key) + 3; var k = j;
        while (k < size(l) and l[k] != `,` and l[k] != `}`) k += 1;
        return decOf(substr(l, j, k - j));
    };
    foreach (var l; read("ledger.jsonl")) {
        if (!has(l, "\"kind\":\"job\"")) continue;
        var a = nil; var b = nil;
        if (has(l, "flies_released")) { a = field(l, "sq_mi_billed"); b = field(l, "block_sq_mi"); if (a != nil and b != nil and a >= b) progN.setBoolValue("release", 1); }
        else { a = field(l, "acres_billed"); b = field(l, "field_acres"); if (a != nil and b != nil and a >= b) progN.setBoolValue("ag", 1); }
    }
    progN.setBoolValue("filled", 1);
    saveState();
};

var progressInit = func {
    backfill();
    # the post() every pay line goes through marks its step
    var plainPost = post;
    post = func(kind, c, memo, extra = nil) {
        var r = plainPost(kind, c, memo, extra);
        var s = stepOfLine(kind, extra);
        if (s != nil) markStep(s);
        return r;
    };
    setlistener(stateN.getNode("fishway-surveyed", 1), func(n) { if (n.getValue()) markStep("fishway"); }, 0, 0);
    # each mission's start checks the order
    var plainBigfoot = start;   start = func { if (gate("bigfoot")) return plainBigfoot(); };
    var plainFw = fwStart;      fwStart = func { if (gate("fishway")) return plainFw(); };
    var plainAg = takeJob;      takeJob = func(i = 0) { if (gate("ag")) return plainAg(i); };
    var plainRel = takeRelease; takeRelease = func(i = -1) { if (gate("release")) return plainRel(i); };
    var n = nextStep();
    careerN.setValue("next-step", n == nil ? "" : n.id);
};
