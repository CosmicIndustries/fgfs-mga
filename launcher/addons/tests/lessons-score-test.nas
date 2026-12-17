# Unit tests for mga-lessons/Nasal/score.nas. Run with nasal-run (same directory):
#   nasal-run ../mga-lessons/Nasal/score.nas lessons-score-test.nas
# GPL-2.0-or-later.

var checks = 0;
var eq = func(name, got, want, tol = 1e-9) {
    checks += 1;
    var ok = 0;
    if (got == nil or want == nil) ok = (got == nil and want == nil);
    elsif (isstr(got) or isstr(want)) ok = (got ~ "") == (want ~ "");
    else ok = math.abs(got - want) <= tol;
    if (!ok) die(sprintf("FAIL %s: got %s, want %s", name, got == nil ? "nil" : got ~ "", want == nil ? "nil" : want ~ ""));
};

# median
eq("median odd", median([3, 1, 2]), 2);
eq("median even", median([4, 1, 3, 2]), 2.5);
eq("median empty", median([]), nil);

# band: time-weighted, edges inclusive
var s = [[1300, 1], [1400, 1], [1401, 2], [1200, 1]];
var r = evalBand(s, 1300, -100, 100, 0.9);
eq("band fraction", r.fraction, 3 / 5);
eq("band score", r.score, 60);
eq("band fails under 90%", r.pass, 0);
eq("band mean", r.mean, (1300 + 1400 + 2 * 1401 + 1200) / 5);
eq("band min", r.min, 1200);
eq("band max", r.max, 1400);
eq("band lowest", r.lowest, 1200);
eq("band highest", r.highest, 1401);
var r2 = evalBand([[79, 1], [84, 1], [89, 1], [74, 1]], 79, -5, 10, 0.75);
eq("asymmetric band +10/-5", r2.fraction, 1);
eq("asymmetric band passes", r2.pass, 1);
var r3 = evalBand([[73.9, 1], [79, 3]], 79, -5, 10, 0.75);
eq("just below -5 is out", r3.fraction, 0.75);
eq("75% passes at 0.75", r3.pass, 1);
var r4 = evalBand([], 79, -5, 10, 0.9);
eq("no samples: score 0", r4.score, 0);
eq("no samples: fails", r4.pass, 0);
eq("no target: fails", evalBand([[1, 1]], nil, -1, 1, 0.5).pass, 0);

# event
eq("event inside", evalEvent(200, 0, 400).pass, 1);
eq("event edge", evalEvent(400, 0, 400).pass, 1);
eq("event short of aim", evalEvent(-10, 0, 400).pass, 0);
eq("event long", evalEvent(401, 0, 400).score, 0);
eq("event open max", evalEvent(5000, 700, nil).pass, 1);
eq("event missing", evalEvent(nil, 0, 1).pass, 0);

# total: weighted, all graded must pass, report lines ignored
var t = total([
    {graded: 1, weight: 3, score: 100, pass: 1},
    {graded: 1, weight: 1, score: 60, pass: 1},
    {graded: 0, weight: 50, score: 0, pass: 0},
]);
eq("total score", t.score, 90);
eq("total grade", t.grade, "meets-standard");
eq("total graded count", t.graded, 2);
var t2 = total([{graded: 1, weight: 1, score: 100, pass: 1}, {graded: 1, weight: 1, score: 95, pass: 0}]);
eq("one miss is not-yet", t2.grade, "not-yet");
eq("nothing graded", total([{graded: 0}]).grade, "not-graded");

# cues: bank first, then pitch trend, drift, heading, speed
eq("bank cue", holdCue(80, 120, 10, 10, -4, 0).key, "bank");
eq("away cue", holdCue(80, 120, 0, 0, 0, 0).key, "alt-away");
eq("vs cue", holdCue(20, -150, 0, 0, 0, 0).key, "vs");
eq("level but off", holdCue(-120, 10, 0, 0, 0, 0).key, "alt-hold");
eq("returning is quiet", holdCue(80, -150, 0, 0, 0, 0) == nil ? "quiet" : "talk", "quiet");
eq("drift cue", holdCue(0, 0, 3, 8, 0.5, 0).key, "drift");
eq("heading cue", holdCue(0, 0, -9, 1, 0, 0).key, "hdg");
eq("speed cue", holdCue(0, 0, 0, 0, 0, -9).key, "ias");
eq("all good", holdCue(30, 40, 3, 2, 1, 4) == nil ? "quiet" : "talk", "quiet");
eq("band cue inside is quiet", bandCue("Downwind", 1320, 1300, -100, 100, "ft", 0) == nil ? "quiet" : "talk", "quiet");
eq("band cue high", bandCue("Downwind", 1420, 1300, -100, 100, "ft", 200).key, "Downwind-high");
eq("band cue slow", bandCue("Final", 63, 70, -5, 10, "kt", 0).key, "Final-slow");
eq("band cue sentence", bandCue("Final", 63, 70, -5, 10, "kt", 0).text, "Final: 7 kt slow. Lower the nose slightly or add power");

eq("path quiet", pathCue(0.2, 5000) == nil ? "quiet" : "talk", "quiet");
eq("path high", pathCue(0.6, 4000).key, "path-high");
eq("path low", pathCue(-1, 3000).key, "path-low");

eq("course quiet", courseCue(0.6) == nil ? "quiet" : "talk", "quiet");
eq("course right", courseCue(2.2).key, "course-right");
eq("course right turns left", find("turn left about 22 deg", courseCue(2.2).text) >= 0 ? "yes" : "no", "yes");
eq("course left capped", find("turn right about 30 deg", courseCue(-5).text) >= 0 ? "yes" : "no", "yes");

eq("loc quiet", locCue(0.2) == nil ? "quiet" : "talk", "quiet");
eq("loc right", locCue(0.5).key, "loc-right");
eq("loc right turns right 5", find("turn right about 5 deg", locCue(0.5).text) >= 0 ? "yes" : "no", "yes");
eq("loc left big turns 10", find("turn left about 10 deg", locCue(-0.8).text) >= 0 ? "yes" : "no", "yes");
eq("gs quiet", gsCue(-0.1) == nil ? "quiet" : "talk", "quiet");
eq("gs needle up is below", gsCue(0.4).key, "gs-below");
eq("gs needle down is above", gsCue(-0.6).key, "gs-above");

# JSON
eq("json string kept", json({rwy: "02"}), '{"rwy":"02"}');
eq("json numbers", json([1, 2.5, -3]), "[1,2.5,-3]");
eq("json nil", json(nil), "null");
eq("json escape", json("a\"b\\c"), '"a\"b\\c"');
eq("json bool", json({ok: jb(1), no: jb(0)}), '{"no":false,"ok":true}');
eq("json sorted keys", json({b: 1, a: {d: nil, c: "x"}}), '{"a":{"c":"x","d":null},"b":1}');

print("lessons-score-test: ", checks, " checks pass");
