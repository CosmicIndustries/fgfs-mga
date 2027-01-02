# test_taf.nas: mga-taf.nas pure parts (distance, the aerodrome weight, the layer at a height). Run by
# test_taf_nasal.sh:  nasal-run math=fgdata/Nasal/math.nas mgataf=mga-taf.nas test_taf.nas
var T = mgataf;
var fails = 0;
var near_eq = func(a, b, tol, what) { if (math.abs(a - b) > tol) { print("FAIL ", what, ": ", a, " vs ", b); fails += 1; } }
# weight: full over the aerodrome (5 statute miles), none past the vicinity (10 statute miles), straight between
near_eq(T.weight(0), 1, 0, "weight at the station");
near_eq(T.weight(5 * 0.868976), 1, 1e-9, "weight at 5 sm");
near_eq(T.weight(7.5 * 0.868976), 0.5, 1e-9, "weight at 7.5 sm");
near_eq(T.weight(10 * 0.868976), 0, 1e-9, "weight at 10 sm");
near_eq(T.weight(50), 0, 0, "weight far away");
# layers: ETAR 520005 (occasional moderate CAT, surface to 5,000 ft) and a severe layer 3,000 to 4,000 ft
var L = [[0, 5000, 2 / 3], [3000, 4000, 1.0]];
near_eq(T.layer_magnitude(L, 0), 2 / 3, 1e-9, "surface");
near_eq(T.layer_magnitude(L, 3500), 1.0, 1e-9, "strongest wins");
near_eq(T.layer_magnitude(L, 5000), 2 / 3, 1e-9, "top of the layer");
near_eq(T.layer_magnitude(L, 5001), 0, 0, "above the layers");
near_eq(T.layer_magnitude([], 100), 0, 0, "no layers");
# distance: KEZM to KWRB (Robins AFB), same formula as mga-winds.nas
near_eq(T.gc_nm(32.2142, -82.9958, 32.6401, -83.5918), 39.5750470, 1e-6, "KEZM-KWRB nm (Python haversine, R 3440.065 nm)");
print(fails ? sprintf("%d failed", fails) : "all passed");
