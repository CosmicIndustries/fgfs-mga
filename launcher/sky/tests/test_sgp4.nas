# test_sgp4.nas: mga-satellites.nas SGP4 and sidereal time against the reference sgp4 package.
# Run by test_sgp4_nasal.sh:  nasal-run math=fgdata/Nasal/math.nas mgasats=mga-satellites.nas test_sgp4.nas DIR
var dir = arg[0];
var S = mgasats;
var lines = func(p) { var out = []; foreach (var l; split("\n", io.readfile(p))) if (size(l)) append(out, split("|", l)); return out; }
var st = {};
foreach (var f; lines(dir ~ "/elements.txt")) {
  var r = { epoch: num(f[2]), bstar: num(f[3]), ecc: num(f[4]), argp: num(f[5]), incl: num(f[6]), ma: num(f[7]),
            n: num(f[8]), raan: num(f[9]) };
  st[f[0]] = S.sgp4_init(r);
}
var worst = 0; var n = 0; var fails = 0;
foreach (var f; lines(dir ~ "/reference.txt")) {
  var p = S.sgp4(st[f[0]], num(f[1]));
  if (p == nil) { print("FAIL ", f[0], " t=", f[1], ": nil"); fails += 1; continue; }
  var dx = p[0] - num(f[2]); var dy = p[1] - num(f[3]); var dz = p[2] - num(f[4]);
  var e = math.sqrt(dx * dx + dy * dy + dz * dz);
  if (e > worst) worst = e;
  if (e > 0.001) { print("FAIL ", f[0], " t=", f[1], " error ", e, " km"); fails += 1; }
  n += 1;
}
print(sprintf("sgp4: %d positions, worst error %.3e km", n, worst));
foreach (var f; lines(dir ~ "/gmst.txt")) {
  var e = math.abs(S.gmst(num(f[0])) - num(f[1]));
  if (e > 1e-9) { print("FAIL gmst ", f[0], " ", e); fails += 1; }
}
# limiting magnitude (SimGear stars.cxx): dark sky 22 -> 6.2 at night, nothing in daylight
var night = S.limiting_magnitude(130 * math.pi / 180, 0, 22.0);
if (math.abs(night[0] - 6.236) > 0.01) { print("FAIL night limit ", night[0]); fails += 1; }
var day = S.limiting_magnitude(40 * math.pi / 180, 0, 22.0);
if (day[0] != 0) { print("FAIL day limit ", day[0]); fails += 1; }
print(fails ? "FAILED " ~ fails : "OK");
if (fails) die("sgp4 tests failed");
