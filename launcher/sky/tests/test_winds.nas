# test_winds.nas: mga-winds.nas pure parts (dates, file parsing, forecast choice, distance, blend, level
# window) against make_winds_reference.py. Run by test_winds_nasal.sh:
#   nasal-run math=fgdata/Nasal/math.nas mgawinds=mga-winds.nas test_winds.nas DIR
var dir = arg[0];
var W = mgawinds;
var fails = 0;
var near_eq = func(a, b, tol, what) { if (math.abs(a - b) > tol) { print("FAIL ", what, ": ", a, " vs ", b); fails += 1; } }
foreach (var l; split("\n", io.readfile(dir ~ "/reference.txt"))) {
  var f = split("|", l);
  if (f[0] == "E") near_eq(W.epoch(num(f[1]), num(f[2]), num(f[3]), num(f[4]), num(f[5]), num(f[6])), num(f[7]), 0, "epoch " ~ l);
  if (f[0] == "G") near_eq(W.gc_nm(num(f[1]), num(f[2]), num(f[3]), num(f[4])), num(f[5]), 1e-6, "distance " ~ l);
}
var bs = W.parse(io.readfile(dir ~ "/winds.txt"));
if (size(bs) != 1) { print("FAIL bulletins ", size(bs)); fails += 1; }
var b = bs[0];
near_eq(size(keys(b.stations)), 4, 0, "stations");
near_eq(b.stations["MCN"][34000][0], 270, 0, "MCN 34000 dir");
near_eq(b.stations["MCN"][34000][1], 103, 0, "MCN 34000 kt");
if (contains(b.stations["DEN"], 3000)) { print("FAIL DEN has no 3000 ft level"); fails += 1; }
var t0 = W.epoch(2026, 12, 17, 14, 0, 0);
if (W.pick(bs, t0) != b) { print("FAIL pick at window start"); fails += 1; }
if (W.pick(bs, t0 - 1) != nil) { print("FAIL pick before window"); fails += 1; }
if (W.pick(bs, W.epoch(2026, 12, 17, 21, 0, 0)) != nil) { print("FAIL pick at window end"); fails += 1; }
var near = [[b.stations["MCN"], 40.0], [b.stations["ATL"], 70.0], [b.stations["SAV"], 120.0]];
foreach (var l; split("\n", io.readfile(dir ~ "/reference.txt"))) {
  var f = split("|", l);
  if (f[0] != "W") continue;
  var w = W.blend(near, num(f[1]));
  near_eq(w[0], num(f[2]), 1e-6, "blend dir " ~ f[1]);
  near_eq(w[1], num(f[3]), 1e-6, "blend kt " ~ f[1]);
}
var one = W.blend([[b.stations["ATL"], 3.0], [b.stations["SAV"], 50.0]], 9000);   # at a station: its own wind
near_eq(one[0], 250, 0, "at station dir"); near_eq(one[1], 23, 0, "at station kt");
var calm = W.blend([[{ 3000: [0, 0] }, 20.0]], 3000);
near_eq(calm[1], 0, 1e-9, "calm");
var L = [3000, 6000, 9000, 12000, 18000, 24000, 30000, 34000, 39000];
var chk = func(alt, first) { var w = W.window(L, alt); if (w[0] != first or size(w) != 5) { print("FAIL window ", alt, ": ", w[0]); fails += 1; } };
chk(0, 3000); chk(5000, 3000); chk(10000, 6000); chk(15000, 9000); chk(20000, 12000);
chk(26000, 18000); chk(31000, 18000); chk(45000, 18000);
if (size(W.window([9000, 12000], 0)) != 2) { print("FAIL short window"); fails += 1; }
print(fails ? sprintf("winds nasal: %d FAILED", fails) : "winds nasal: all passed");
