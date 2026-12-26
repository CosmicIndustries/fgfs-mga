#!/usr/bin/env bash
# Tests for the career launcher (fgfs-mga career) in a throwaway FlightGear home. GPL-2.0-or-later.
#   bash launcher/tools/tests/test-career.sh
# With PySide6, also opens the window offscreen and saves a picture of it (CAREER_SHOT=path to keep it).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOL="$HERE/../fgfs-mga-career"
NAS="$HERE/../../addons/mga-career/Nasal/progress.nas"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export FG_HOME="$T/fg" HOME="$T/home"; mkdir -p "$FG_HOME" "$HOME"
E="$FG_HOME/Export/mga-career"
N=0; F=0
ok()  { N=$((N+1)); echo "PASS  $*"; }
bad() { N=$((N+1)); F=$((F+1)); echo "FAIL  $*"; }
has() { grep -qF -- "$2" <<<"$1" && ok "$3" || bad "$3 (missing: $2)"; }
st() { python3 -I "$TOOL" "$@" 2>&1; }

# the order matches mga-career's Nasal/progress.nas
nas="$(grep -o 'id: "[a-z]*"' "$NAS" | cut -d'"' -f2 | tr '\n' ' ')"
py="$(python3 -I -c 'import importlib.util,sys; s=importlib.util.spec_from_loader("c", loader=None); m=importlib.util.module_from_spec(s); exec(open(sys.argv[1]).read().replace("if __name__ == \"__main__\":","if False:"), m.__dict__); print(" ".join(m.IDS)+" ")' "$TOOL")"
[[ "$nas" == "$py" ]] && ok "mission order matches progress.nas ($py)" || bad "order differs: nasal [$nas] launcher [$py]"

out="$(st list)"; has "$out" "No career yet" "a new pilot has no career yet"
has "$out" "lesson  First paid lesson: the traffic pattern  [next]" "the lesson comes first"
has "$out" "bigfoot Bigfoot photo hunt  [locked]" "Bigfoot locked"
out="$(st fly bigfoot -n)"; rc=$?
[[ $rc == 3 ]] && ok "flying a locked mission is refused" || bad "locked mission rc $rc"
has "$out" "Missions open in order: First paid lesson" "says which comes first"
out="$(st fly lesson -n)"; has "$out" "warrior --career --lesson pattern" "the lesson flies the Warrior pattern lesson in career mode"
out="$(st fly 1 -n)"; has "$out" "--lesson pattern" "missions can be picked by number"

mkdir -p "$E"
cat > "$E/career.xml" <<'X'
<?xml version="1.0"?>
<PropertyList><enabled type="bool">true</enabled><balance-cents type="double">123456</balance-cents>
<hobbs-hours type="double">3.25</hobbs-hours><home-field type="string">KEZM</home-field>
<owned><hangar><bought type="bool">true</bought></hangar></owned></PropertyList>
X
echo '{"kind":"lesson","amount_cents":8636}' > "$E/ledger.jsonl"
out="$(st list)"; has "$out" "Balance \$1,234.56, 3.2 Hobbs hours, home field KEZM, owned: T-hangar" "career summary from career.xml"
has "$out" "[done]" "a paid lesson counts"; has "$out" "bigfoot Bigfoot photo hunt  [next]" "Bigfoot next after the lesson"
echo '{"kind":"mission","mission":"bigfoot-photo-hunt","grade":"blurry"}' >> "$E/ledger.jsonl"
out="$(st list)"; has "$out" "bigfoot Bigfoot photo hunt  [next]" "a blurry photo doesn't count"
echo '{"kind":"mission","mission":"bigfoot-photo-hunt","grade":"clear"}' >> "$E/ledger.jsonl"
out="$(st list)"; has "$out" "fishway Fish passage survey at Juliette Dam  [next]" "the survey next after a clear photo"
out="$(st fly fishway -n)"; has "$out" "--airport KMAC -- --prop:/sim/mga-career/fishway/autostart=true" "the survey starts from KMAC with the survey on"
echo '{"mission":"fish-passage-survey","outcome":"called off"}' > "$E/missions.jsonl"
out="$(st list)"; has "$out" "fishway Fish passage survey at Juliette Dam  [next]" "a called-off survey doesn't count"
echo '{"mission":"fish-passage-survey","outcome":"all five photographed"}' >> "$E/missions.jsonl"
out="$(st list)"; has "$out" "release Sterile fly release  [next]" "the release next after the survey"
echo '{"kind":"job","flies_released":10,"sq_mi_billed":5,"block_sq_mi":25}' >> "$E/ledger.jsonl"
out="$(st list)"; has "$out" "release Sterile fly release  [next]" "a part-billed block doesn't count"
echo '{"kind":"job","flies_released":750000,"sq_mi_billed":25,"block_sq_mi":25}' >> "$E/ledger.jsonl"
out="$(st list)"; has "$out" "ag      Ag spraying job  [next]" "ag last"
echo '{"kind":"job","acres_billed":320,"field_acres":320}' >> "$E/ledger.jsonl"
out="$(st list)"; has "$out" "Every mission is done" "all done"
# progress/ in career.xml counts too (written by progress.nas)
rm -f "$E/ledger.jsonl" "$E/missions.jsonl"
sed -i 's|</PropertyList>|<progress><lesson type="bool">true</lesson><bigfoot type="bool">true</bigfoot></progress><fishway-surveyed type="bool">true</fishway-surveyed></PropertyList>|' "$E/career.xml"
out="$(st list)"; has "$out" "release Sterile fly release  [next]" "career.xml progress and the survey mark count"
# the test career: everything open
out="$(st --profile test list)"; has "$out" "bigfoot Bigfoot photo hunt  [open]" "test career: later missions open"
out="$(st --profile test fly ag -n)"; has "$out" "at502b --career-test" "test career flies with --career-test"
out="$(st --profile mine fly lesson -n)"; has "$out" "--prop:string:/sim/mga-career/profile=mine" "another profile passes its name"
# the ag season, from mga-career's data/ag-jobs.xml (March to November)
note="$(python3 -I -c 'import sys,datetime; g={"__file__": sys.argv[1]}; exec(open(sys.argv[1]).read().replace("if __name__ == \"__main__\":","if False:"), g); m=[x for x in g["MISSIONS"] if x["id"]=="ag"][0]; print(g["season_note"](m, datetime.date(2027,1,10))+"|"+g["season_note"](m, datetime.date(2027,7,1)))' "$TOOL")"
has "$note" "out of season now: farmers book it from March" "ag out of season in January, open from March"
[[ "${note#*|}" == "" ]] && ok "no season note in July" || bad "season note in July: ${note#*|}"
# list --json, for FlightGear's launcher Career page (Career.qml reads these keys)
js="$(st list --json)"
jc="$(python3 -I -c 'import json,sys; d=json.loads(sys.stdin.read()); m=d["missions"]; print(d["balance"], d["hobbs"], d["home"], ",".join(d["owned"]), d["next"], d["done_count"], " ".join(x["id"]+":"+x["status"] for x in m), all(k in m[0] for k in ("n","title","where","aircraft","brief","in_sim","season","picture")))' <<<"$js" 2>&1)"
has "$jc" "\$1,234.56 3.2 KEZM T-hangar release 3 lesson:done bigfoot:done fishway:done release:next ag:locked True" "list --json gives the page its balance, missions and statuses"
jt="$(st --profile test list --json | python3 -I -c 'import json,sys; print(" ".join(x["status"] for x in json.load(sys.stdin)["missions"]))' 2>&1)"
[[ "$jt" == "next open open open open" ]] && ok "list --json: the test career opens every mission" || bad "test career json statuses: $jt"
grep -q 'requestMgaCareer' "$HERE/../../../flightgear-2024.1.7/flightgear-launcher-career-page.patch" && grep -q '"career"), QStringLiteral("list"), QStringLiteral("--json")' "$HERE/../../../flightgear-2024.1.7/flightgear-launcher-career-page.patch" \
  && ok "the launcher Career page asks for career list --json" || bad "launcher patch doesn't run career list --json"
# fgfs-mga knows the subcommand
grep -q 'career)        echo fgfs-mga-career' "$HERE/../../src/fgfs-mga" && ok "fgfs-mga career runs this tool" || bad "fgfs-mga has no career subcommand"
# the window, offscreen
if python3 -c 'from PySide6 import QtWidgets' 2>/dev/null; then
  shot="${CAREER_SHOT:-$T/career.png}"
  QT_QPA_PLATFORM=offscreen DISPLAY=:0 FGFS_MGA_CAREER_SHOT="$shot" timeout 60 python3 -I "$TOOL" >/dev/null 2>&1
  [[ -s "$shot" ]] && ok "the career window opens (picture saved)" || bad "the career window did not open"
else
  echo "SKIP  career window (no PySide6)"
fi
echo; echo "$N checks, $F failed"; (( F == 0 ))
