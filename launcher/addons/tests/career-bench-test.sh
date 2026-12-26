#!/usr/bin/env bash
# Tests for the mga-career add-on (fgfs-mga, GPL-2.0-or-later).
#
#   bash launcher/addons/tests/career-bench-test.sh [unit|flight|all]
#
# unit    Nasal syntax of every mga-career file and the core unit tests (career-core-test.nas) with
#         SimGear's own interpreter (nasal-run), XML well-formed, the ledger tool's Python tests.
#         nasal-run links libSimGearCore: the system one, or the bench's (BENCH/prefix-openal).
# flight  one real Warrior traffic pattern on the cloud test bench (tests/bench/fly-pattern.sh, PHNL
#         04L) with the Warrior pattern lesson, career mode on, and the test-only career-driver
#         add-on, which runs a Bigfoot hunt (photos graded not-in-frame, blurry, clear) and buys the
#         hangar from a test rates file ($500 to start, hangar $1,000). Then checks the ledger: start,
#         mission, purchase, lesson pay and the rental billed by the Hobbs, with the balance adding up.
# Never on the board's screen: on the ROCK 5B+ fly with fgfs-mga.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADD="$(cd "$HERE/.." && pwd)"
REPO="$(cd "$ADD/../.." && pwd)"
CAR="$ADD/mga-career"
WHAT="${1:-all}"
BENCH="${BENCH:-$HOME/fgbench}"
fail=0
ok() { printf 'PASS  %s\n' "$*"; }
bad() { printf 'FAIL  %s\n' "$*"; fail=1; }
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT

unit() {
  local libs=(-lSimGearCore) inc=()
  if [[ -f "$BENCH/prefix-openal/lib/libSimGearCore.a" ]]; then
    inc=(-I"$BENCH/prefix-openal/include"); libs=("$BENCH/prefix-openal/lib/libSimGearCore.a")
  fi
  if gcc "${inc[@]}" -c "$HERE/nasal-run.c" -o "$work/nr.o" 2>"$work/cc.err" &&
     g++ "$work/nr.o" -o "$work/nasal-run" "${libs[@]}" -lz -lpthread 2>>"$work/cc.err"; then
    if "$work/nasal-run" --check "$CAR"/addon-main.nas "$CAR"/Nasal/*.nas "$HERE"/career-driver/addon-main.nas "$HERE"/fishway-driver/addon-main.nas; then
      ok "Nasal syntax"; else bad "Nasal syntax"; fi
    if "$work/nasal-run" "$HERE/nasal-fg-prelude.nas" "$CAR/Nasal/core.nas" "$HERE/career-core-test.nas"; then
      ok "career core unit tests"; else bad "career core unit tests"; fi
    if "$work/nasal-run" "$HERE/nasal-fg-prelude.nas" "$CAR/Nasal/core.nas" "$HERE/progress-stubs.nas" "$CAR/Nasal/progress.nas" "$HERE/progress-test.nas"; then
      ok "mission order unit tests"; else bad "mission order unit tests"; fi
  else
    bad "could not build nasal-run: $(head -3 "$work/cc.err")"
  fi
  local x=0
  for f in "$CAR"/*.xml "$CAR"/data/*.xml "$HERE"/career-driver/*.xml "$HERE"/fishway-driver/*.xml; do xmllint --noout "$f" || x=1; done
  (( x )) && bad "XML well-formed" || ok "XML well-formed"
  if (cd "$CAR/tools" && python3 -m unittest -q test_career_report 2>"$work/py.err"); then ok "ledger tool tests"
  else bad "ledger tool tests: $(tail -3 "$work/py.err")"; fi
  # the models in the add-on are the ones the generator makes
  python3 "$CAR/tools/make_models.py" "$work/models" >/dev/null
  local mm=0 m
  for m in "$work"/models/*.ac; do cmp -s "$m" "$CAR/Models/$(basename "$m")" || mm=1; done
  (( mm )) && bad "models differ from make_models.py" || ok "models match make_models.py"
  # the realistic Bigfoot: textured AC3D, texture next to it, polygon budget, 2.74 m tall
  if python3 - "$CAR/Models/bigfoot.ac" <<'PY'
import os, re, sys
p = sys.argv[1]; t = open(p).read()
tex = re.search(r'texture "([^"]+)"', t).group(1)
assert os.path.isfile(os.path.join(os.path.dirname(p), tex)), "texture missing"
nsurf = sum(int(n) for n in re.findall(r"numsurf (\d+)", t))
assert 1000 < nsurf <= 20000, nsurf
ys = [float(l.split()[1]) for l in t.split("numvert")[1].split("numsurf")[0].strip().split("\n")[1:]]
assert abs(max(ys) - 2.74) < 0.03 and abs(min(ys)) < 0.01, (min(ys), max(ys))
PY
  then ok "realistic Bigfoot model: textured, under 20K faces, 2.74 m"; else bad "realistic Bigfoot model checks"; fi
}

flight() {
  local BH="$BENCH/home" EX run="career-$(date -u +%H%M%S)"
  EX="$BH/.fgfs/Export"
  [[ -x "$BH/builds/flightgear-2024.1.7/build/src/Main/fgfs" ]] || { bad "no bench at $BENCH (tests/bench/setup-fg-bench.sh)"; return; }
  rm -rf -- "${EX:?}/mga-career"
  mkdir -p "$EX/mga-career"
  sed -e 's|<price type="double">30000</price>|<price type="double">1000</price>|' \
      "$CAR/data/career-rates.xml" > "$EX/mga-career/career-rates.xml"
  BENCH="$BENCH" RUNWAY=04L bash "$REPO/tests/bench/fly-pattern.sh" "$run" -- \
    --addons "$REPO/tests/bench/addons/bench-pattern $ADD/mga-lessons $CAR $HERE/career-driver" \
    --lesson warrior-pattern --career --prop:/sim/mga-career/screenshots=false --prop:/sim/mga-career/all-open=true
  local rc=$? log="$EX/bench/$run.fgfs.log"
  (( rc == 0 )) && ok "bench pattern flown" || bad "bench pattern (fly-pattern.sh exit $rc)"
  grep -a "career-driver: " "$log" | sed 's/.*career-driver: /  driver: /'
  grep -a "mga-career: " "$log" | sed 's/.*mga-career: /  career: /' | head -40
  grep -aq "career-driver: done" "$log" && ok "driver ran every step" || bad "driver did not finish"
  grep -aq "career-driver: FAIL" "$log" && bad "driver checks (see FAIL lines)" || ok "driver checks"
  local L="$EX/mga-career/ledger.jsonl"
  [[ -s "$L" ]] || { bad "no ledger"; return; }
  python3 -I "$CAR/tools/career_report.py" --check "$L" && ok "ledger checks" || bad "ledger checks"
  python3 -I "$CAR/tools/career_report.py" "$L"
  python3 -I - "$L" "$EX/mga-career/missions.jsonl" <<'PY' && ok "ledger has each kind with the right sign" || bad "ledger contents"
import json, sys
rows = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
k = {}
for r in rows:
    k.setdefault(r["kind"], []).append(r)
def need(c, msg):
    if not c:
        print("  missing:", msg); sys.exit(1)
need(k.get("start") and k["start"][0]["amount_cents"] == 50000, "start $500")
need(k.get("mission") and k["mission"][0]["amount_cents"] >= 150000 and k["mission"][0]["grade"] == "clear", "mission paid for a clear photo")
need(k.get("purchase") and k["purchase"][0]["amount_cents"] == -100000, "hangar bought for $1,000")
need(k.get("lesson") and k["lesson"][0]["amount_cents"] > 0, "lesson pay for the pattern")
need(k.get("rental") and k["rental"][-1]["amount_cents"] < 0 and k["rental"][-1]["hobbs_tenths"] >= 1, "rental by the Hobbs")
need(k.get("tax-estimate") and k["tax-estimate"][0]["amount_cents"] < 0 and k["tax-estimate"][0]["tax_year"] == 2026, "estimated tax paid")
need(k.get("tax-federal") and k["tax-federal"][0]["tax_year"] == 2026, "2026 federal return")
need(k.get("tax-state") and k["tax-state"][0]["amount_cents"] < 0, "Georgia return")
need(k.get("job") and k["job"][0]["amount_cents"] > 0 and k["job"][0]["acres_billed"] == k["job"][0]["field_acres"]
     and k["job"][0]["farm_avgas_gal"] > 0, "ag job billed with the fuel burned")
need([j for j in k.get("job", []) if j.get("job") == "medfly-la" and j["flies_released"] > 0 and "farm_avgas_gal" not in j],
     "bug drop job billed with the flies released (no farm fuel credit)")
m = [json.loads(l) for l in open(sys.argv[2]) if l.strip()][-1]
g = [p["grade"] for p in m["photos"]]
print("  photos:", g, "paid", m["paid_cents"])
need(g[-3:] == ["not-in-frame", "blurry", "clear"] and m["outcome"] == "clear photo", "photo grades")
PY
  python3 -I - "$EX/mga-career/photos.jsonl" <<'PY' && ok "each photo kept for the logbook" || bad "photos.jsonl"
import json, sys
ph = [json.loads(l) for l in open(sys.argv[1]) if l.strip()]
print("  photos kept:", [(p["grade"], p["airport"], p["file"]) for p in ph])
assert [p["grade"] for p in ph][-3:] == ["not-in-frame", "blurry", "clear"]
assert all(p["schema"] == "mga-career-photo/1" and p["real_local"] and p["subject"] == "Bigfoot" for p in ph)
PY
}

case "$WHAT" in
  unit) unit ;;
  flight) flight ;;
  all) unit; flight ;;
  *) echo "usage: $0 [unit|flight|all]" >&2; exit 64 ;;
esac
exit $fail
