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
# Events: a dog now and then, one clip at a time, at a level the model gives.
mgaAmbient.base = "/x";
var E = mgaAmbient.EventLayer.new("dogs", ["d1", "d2", "d3"]);
var st = { agl_m: 0, wind_mps: 6, inside: 0 };
var n0 = size(played);
for (var t = 0; t < 600; t += 0.05) E.tick(t, 0.05, 360, st, 0, 1);    # 360 an hour: about one every 10 s
var evs = subvec(played, n0);
check(size(evs) > 25 and size(evs) < 90, "about one every 10 s, none overlapping (" ~ size(evs) ~ ")");
var vmax = 0; var vmin = 1;
foreach (var p; evs) { if (p.volume > vmax) vmax = p.volume; if (p.volume < vmin) vmin = p.volume;
                       check(p.queue == "mga-ambient-dogs", "events on their own queue"); }
check(vmax <= 1 and vmin > 0, "volumes in range");
check(20 * math.ln(vmax / vmin) / math.ln(10) > 6, "distance and wind vary the level (" ~ vmin ~ " to " ~ vmax ~ ")");
check(E.last_text != "", "the window gets a line about the last one");
var n1 = size(played);
for (var t = 600; t < 700; t += 0.05) E.tick(t, 0.05, 360, st, 0, 0);    # sound off or paused
check(size(played) == n1, "nothing while paused");
check(props_set["/sim/sound/mga-ambient-dogs/volume"] == 0, "queue silenced while paused");
# The update keeps going when working out the levels fails, and says so in the window.
var R = "/sim/mga-ambient";
setprop(R ~ "/enabled", 1); setprop("/sim/sound/enabled", 1);
mgaAmbient.started = 1;
mgaAmbient.layers = { rain: mgaAmbient.Layer.new("rain", 12, ["a", "b"]) };
mgaAmbient.layers.rain.set_gain(0.5);
mgaAmbient.event_layers = {};
var good_refresh = mgaAmbient.refresh;
mgaAmbient.refresh = func(on) { mgaAmbient.targets = { rain: 0.5 }; };
mgaAmbient.update();                       # a good refresh first (the first update also snaps)
mgaAmbient.refresh = func(on) { die("test failure") };
var ticked = 0;
mgaAmbient.layers.rain.tick = func(now, playing) { ticked += 1; };
mgaAmbient.last_state_t = -10;
mgaAmbient.update();
check(find("problem in levels", getprop(R ~ "/status") or "") == 0, "failure shown in the window (" ~ (getprop(R ~ "/status") or "") ~ ")");
check(ticked == 1, "clips still handled after a failed refresh");
mgaAmbient.layers.rain.tick = mgaAmbient.Layer.tick;
# A change of the cabin switch or level is heard at once (no 2 s fade).
mgaAmbient.refresh = func(on) { mgaAmbient.targets = on ? { rain: getprop(R ~ "/cabin-open") ? 0.8 : 0.2 } : {}; };
setprop(R ~ "/cabin-open", 0); mgaAmbient.last_state_t = -10; mgaAmbient.update();
var g0 = mgaAmbient.layers.rain.gain;
setprop(R ~ "/cabin-open", 1); mgaAmbient.update();
check(mgaAmbient.layers.rain.gain == 0.8, "cabin switch heard at once (" ~ g0 ~ " to " ~ mgaAmbient.layers.rain.gain ~ ")");
setprop(R ~ "/enabled", 0); mgaAmbient.update();
check(mgaAmbient.layers.rain.gain == 0, "switching off is heard at once (" ~ mgaAmbient.layers.rain.gain ~ ")");
# Listen to: one layer alone.
mgaAmbient.refresh = good_refresh;
var M0 = mgaAmbient.M;
mgaAmbient.M = { levels: func(s) { { rain: { dba: 50 }, wind: { dba: 40 } } }, events: func(s) { { dogs: { per_h: 6 } } },
                 gain: func(d, t) { d / 100 } };
mgaAmbient.state = func { {} };
mgaAmbient.publish = func(s, lv) {};
setprop(R ~ "/solo", "wind"); mgaAmbient.refresh(1);
check(!contains(mgaAmbient.targets, "rain") and mgaAmbient.targets.wind == 0.4, "Listen to wind plays the wind alone");
check(!contains(mgaAmbient.events_now, "dogs"), "and no dogs");
setprop(R ~ "/solo", "all layers"); mgaAmbient.refresh(1);
check(contains(mgaAmbient.targets, "rain") and contains(mgaAmbient.events_now, "dogs"), "all layers again");
mgaAmbient.M = M0;
print(fails ? fails ~ " failed" : "player: all passed");
