# Checks of ambient.nas's Layer (shuffle and level wobble), run by test_nasal.sh.
var fails = 0;
var check = func(ok, what) { if (!ok) { print("FAIL: " ~ what); fails += 1; } };
var L = mgaAmbient.Layer.new("rain", 12, ["a", "b", "c", "d"]);
L.set_gain(0.5);
# 400 clips: each round of 4 uses every clip once, never the same twice running
var seen = [];
for (var t = 0; t < 2400; t += 6) L.tick(t, 1);
check(size(played) == 400, "a clip every half slot (" ~ size(played) ~ ")");
var lo = 1e9; var hi = -1e9; var sum = 0;
for (var k = 0; k < size(played); k += 1) {
    var p = played[k];
    if (k > 0) check(p.file != played[k - 1].file, "clip " ~ k ~ " repeats the one before");
    if (math.mod(k, 4) == 3) {
        var r = {};
        for (var j = k - 3; j <= k; j += 1) r[played[j].file] = 1;
        check(size(r) == 4, "round ending at " ~ k ~ " plays every clip once");
    }
    var db = 20 * math.ln(p.volume) / math.ln(10);
    if (db < lo) lo = db; if (db > hi) hi = db; sum += db;
    check(p.queue == (math.mod(k, 2) ? "mga-ambient-rain-b" : "mga-ambient-rain-a"), "queues alternate");
}
check(lo >= -0.7501 and hi <= 0.7501, "wobble within 0.75 dB (" ~ lo ~ " to " ~ hi ~ ")");
check(hi - lo > 1.0, "wobble used (" ~ lo ~ " to " ~ hi ~ ")");
check(math.abs(sum / size(played)) < 0.15, "wobble averages out (" ~ (sum / size(played)) ~ " dB)");
var one = mgaAmbient.Layer.new("frogs", 16, ["x"]);
one.set_gain(0.5); one.tick(0, 1);
check(played[-1].file == "x", "a single clip still plays");
print(fails ? fails ~ " failed" : "player: all passed");
