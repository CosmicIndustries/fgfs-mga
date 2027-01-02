#!/usr/bin/env bash
# Tests for fgfs-mga board (launcher/tools/fgfs-mga-board) in a throwaway HOME:
# update from a local "GitHub", the aircraft copies with backups, the ADDONS fix, the menu action,
# the stops (board copy with its own changes or commits), and the check list (mark, report, fly -n).
set -u
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
export FGFS_MGA_NO_LIDAR=1   # never pip-install the lidar reader from a test run
export FGFS_MGA_NO_AMBIENT_DOWNLOAD=1   # nor download the ambient recordings
unset FGFS_MGA_REPO FGFS_MGA_CONF FGFS_MGA_SHARE DISPLAY WAYLAND_DISPLAY QT_QPA_PLATFORM
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok    $*"; }
bad() { fail=$((fail+1)); echo "FAIL  $*"; }
has() { grep -qF -- "$2" <<<"$1" && ok "$3" || { bad "$3"; printf '%s\n' "$1" | tail -20 | sed 's/^/      /'; }; }
git_q() { git -c user.name=t -c user.email=t@t "$@" >/dev/null 2>&1; }

# "GitHub": a bare copy of this checkout's HEAD (committed work only)
git clone -q --bare "$REPO" "$T/fgfs-mga.git"
git -C "$T/fgfs-mga.git" update-ref refs/heads/main "$(git -C "$REPO" rev-parse HEAD)"
git -C "$T/fgfs-mga.git" symbolic-ref HEAD refs/heads/main
B="$HOME/builds/fgfs-mga-repo"
git clone -q "$T/fgfs-mga.git" "$B"
OLD="$(git -C "$B" rev-parse HEAD)"
# GitHub moves on by one commit, so the board is one behind (works in a shallow CI checkout too)
git clone -q "$T/fgfs-mga.git" "$T/work" && git_q -C "$T/work" commit --allow-empty -m newer && git_q -C "$T/work" push origin HEAD:main
NEW="$(git -C "$T/fgfs-mga.git" rev-parse main)"

# what the board has installed already
mkdir -p "$HOME/.fgfs/Aircraft/SenecaII" "$HOME/.fgfs/Aircraft/PA28/Models/Cosmic-G500" "$HOME/.config/fgfs-mga"
echo old > "$HOME/.fgfs/Aircraft/SenecaII/PA44-180-set.xml"
echo old > "$HOME/.fgfs/Aircraft/PA28/Models/Cosmic-G500/glass.nas"
mkdir -p "$HOME/.fgfs/Aircraft/Cosmic-YFQ44/Nasal"; echo old > "$HOME/.fgfs/Aircraft/Cosmic-YFQ44/Nasal/carrier-start.nas"
# Dec 26: an earlier update left a backup copy of the UFO in the aircraft folder, and FlightGear loaded it
mkdir -p "$HOME/.fgfs/Aircraft/cosmic-ufo-east-beach.bak-20261225"; echo old > "$HOME/.fgfs/Aircraft/cosmic-ufo-east-beach.bak-20261225/cosmic-ufo-east-beach-set.xml"
printf '# mine\nADDONS="Logbook mga-checklist"   # my list\nPILOT=Test\n' > "$HOME/.config/fgfs-mga/config"
mkdir -p "$HOME/.local/share/applications"
printf '[Desktop Entry]\nType=Application\nName=FlightGear MGA\nExec=fgfs-mga --launcher\nActions=controls;\n\n[Desktop Action controls]\nName=Controls\nExec=fgfs-mga controls gui\n' \
  > "$HOME/.local/share/applications/fgfs-mga.desktop"

TOOL="$REPO/launcher/tools/fgfs-mga-board"
DAY="$(date +%Y%m%d)"

# --- dry run changes nothing
out="$(python3 "$TOOL" update -n 2>&1)"
has "$out" "[dry-run] would pull 1 new commit" "dry run says what it would pull"
[[ "$(git -C "$B" rev-parse HEAD)" == "$OLD" ]] && ok "dry run left the board copy alone" || bad "dry run moved the board copy"
[[ "$(cat "$HOME/.fgfs/Aircraft/SenecaII/PA44-180-set.xml")" == old ]] && ok "dry run left SenecaII alone" || bad "dry run changed SenecaII"

# --- a board copy with its own changes: stop, change nothing
echo x >> "$B/README.md"
out="$(python3 "$TOOL" update 2>&1)"; rc=$?
has "$out" "has changes of its own" "stops on the board copy's own changes"; has "$out" "README.md" "names the changed file"
[[ $rc -ne 0 && "$(git -C "$B" rev-parse HEAD)" == "$OLD" ]] && ok "nothing pulled" || bad "pulled over local changes"
git -C "$B" checkout -q -- README.md

# --- the real update
out="$(python3 "$TOOL" update 2>&1)"; rc=$?
[[ "$(git -C "$B" rev-parse HEAD)" == "$NEW" ]] && ok "board copy pulled to GitHub main" || bad "board copy not at main"
has "$out" "undo point: ${OLD:0:7}" "names the undo point"
has "$out" "== 2. launcher, tools and add-ons" "install.sh ran"
[[ -f "$HOME/.local/share/fgfs-mga/tools/fgfs-mga-board" ]] && ok "board tool installed" || bad "board tool not installed"
[[ -f "$HOME/.fgfs/FlightGear-2024.1-Addons-MGA/mga-lessons/addon-main.nas" ]] && ok "add-ons installed" || bad "add-ons not installed"
[[ -f "$HOME/cosmic-fleet/backups/SenecaII.bak-$DAY/PA44-180-set.xml" && "$(cat "$HOME/cosmic-fleet/backups/SenecaII.bak-$DAY/PA44-180-set.xml")" == old ]] \
  && ok "SenecaII backed up first" || bad "no SenecaII backup"
[[ -f "$HOME/.fgfs/Aircraft/SenecaII/PA44-180-nxi-set.xml" ]] && ok "Seminole NXi copied" || bad "Seminole NXi missing"
cmp -s "$HOME/.fgfs/Aircraft/PA28/Models/Cosmic-G500/glass.nas" "$REPO/aircraft/fleet-round/built/PA28/Models/Cosmic-G500/glass.nas" \
  && [[ "$(cat "$HOME/cosmic-fleet/backups/PA28__Models__Cosmic-G500.bak-$DAY/glass.nas")" == old ]] && ok "glass.nas replaced, old one kept" || bad "glass.nas"
cmp -s "$HOME/.fgfs/Aircraft/Cosmic-YFQ44/Nasal/carrier-start.nas" "$REPO/aircraft/next-gen/built/Cosmic-YFQ44/Nasal/carrier-start.nas" \
  && [[ "$(cat "$HOME/cosmic-fleet/backups/Cosmic-YFQ44.bak-$DAY/Nasal/carrier-start.nas")" == old ]] && ok "Fury carrier files refreshed, old one kept" || bad "Fury carrier files"
[[ ! -e "$HOME/.fgfs/Aircraft/cosmic-ufo-east-beach.bak-20261225" && -f "$HOME/cosmic-fleet/backups/cosmic-ufo-east-beach.bak-20261225/cosmic-ufo-east-beach-set.xml" ]] \
  && ok "old UFO backup copy moved out of the aircraft folder (Dec 26: it loaded in place of the UFO)" || bad "old UFO backup still in ~/.fgfs/Aircraft"
[[ -z "$(find "$HOME/.fgfs/Aircraft" -maxdepth 3 -name '*.bak-*' -type d)" ]] && ok "no backup folders left in ~/.fgfs/Aircraft" || bad "backup folders in ~/.fgfs/Aircraft: $(find "$HOME/.fgfs/Aircraft" -maxdepth 3 -name '*.bak-*' -type d)"
[[ ! -e "$HOME/.fgfs/Aircraft/Cosmic-FAXX" ]] && ok "carrier jet not installed is left alone" || bad "uninstalled carrier jet was created"
[[ -f "$HOME/.fgfs/Aircraft/cosmic-ufo-east-beach/cosmic-ufo-east-beach-set.xml" ]] \
  && ok "Cosmic UFO installed fresh, no stand-in needed" || bad "Cosmic UFO not installed"
cmp -s "$HOME/.fgfs/Aircraft/cosmic-ufo-east-beach/cosmic-ufo.ac" "$REPO/aircraft/cosmic-ufo-east-beach/cosmic-ufo.ac" \
  && ok "Cosmic UFO hull copied" || bad "Cosmic UFO hull not copied"
[[ -f "$HOME/.fgfs/Aircraft/PA28/Models/Cosmic-G500/GenericEISPublisher-PA28.nas" ]] \
  && ok "the publisher glass.nas needs came with it (Dec 17: dark Archer G1000)" || bad "GenericEISPublisher-PA28.nas missing"
cmp -s "$HOME/.fgfs/Aircraft/PA28/Models/Cosmic-G500/CosmicNXi.nas" "$REPO/aircraft/fleet-round/built/PA28/Models/Cosmic-G500/CosmicNXi.nas" \
  && ok "CosmicNXi.nas came with the folder" || bad "CosmicNXi.nas not copied"
has "$out" "R22 not installed" "Cabri step says the R22 is missing"
has "$out" "5b. ambient sound recordings" "ambient sound step runs"
has "$out" "FGFS_MGA_NO_AMBIENT_DOWNLOAD is set" "ambient step downloads nothing in a test"
has "$(cat "$HOME/.config/fgfs-mga/config")" 'ADDONS="mga-logbook Logbook mga-checklist' "mga-logbook goes first in the user's ADDONS"
has "$(cat "$HOME/.config/fgfs-mga/config")" 'mga-efb mga-gtn mga-lessons mga-career mga-wildlife mga-ambient mga-lightbar mga-airstart mga-oxygen mga-menu mga-launcher-extras"   # my list' "new add-ons appended, comment kept"
has "$(cat "$HOME/.config/fgfs-mga/config")" 'PILOT=Test' "rest of the config kept"
[[ -f "$HOME/.config/fgfs-mga/config.bak-$DAY" ]] && ok "config backed up" || bad "no config backup"
has "$out" "Not done by this button" "says what still needs a rebuild"
d="$(cat "$HOME/.local/share/applications/fgfs-mga.desktop")"
has "$d" "[Desktop Action board]" "menu entry gets a Board action"; has "$d" "Actions=controls;board;" "action listed once"

# --- second run: nothing new, no second backups, no ADDONS change
before="$(cat "$HOME/.config/fgfs-mga/config")"
out="$(python3 "$TOOL" update 2>&1)"
has "$out" "already up to date" "second run: already up to date"
has "$out" "already has every default add-on" "second run: ADDONS left alone"
[[ "$before" == "$(cat "$HOME/.config/fgfs-mga/config")" ]] && ok "config unchanged on second run" || bad "config changed again"
[[ "$(grep -c '^\[Desktop Action board\]' "$HOME/.local/share/applications/fgfs-mga.desktop")" == 1 ]] && ok "Board action not doubled" || bad "Board action doubled"

# --- local commits on main: stop
git_q -C "$B" commit --allow-empty -m local
out="$(python3 "$TOOL" update 2>&1)"; has "$out" "commit(s) that aren't on GitHub" "stops on local commits"
git_q -C "$B" reset --hard origin/main

# --- the launcher runs it
FG="$HOME/.local/bin/fgfs-mga"
# How many checks the installed copy has (from the committed list, so other packages can add checks).
NCHK="$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["checks"]))' "$B/launcher/board-checks.json")"
# The list hides passed checks; run it in a scratch copy of the board copy whose "confirmed" passes are cleared,
# so these counts don't depend on which checks the user has reported passing.
S="$T/scratch"; git clone -q "$B" "$S"
python3 - "$S/launcher/board-checks.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["confirmed"] = []
open(sys.argv[1], "w").write(json.dumps(d, indent=2) + "\n")
PY
git_q -C "$S" commit -am "no confirmed passes"
export FGFS_MGA_REPO="$S"
out="$("$FG" board checks 2>&1)"
has "$out" "2-minute checks: $NCHK to fly, 0 with a problem, 0 passed" "fgfs-mga board checks lists the checks"
has "$out" "fly: fgfs-mga --lesson warrior-pattern" "shows the fgfs-mga words for each check"
out="$("$FG" board fly 1 -n 2>&1)"; has "$out" "--lesson warrior-pattern -n" "fly -n runs fgfs-mga's dry run"
out="$("$FG" board fly night-sky -n 2>&1)"; has "$out" "warrior -n -- --timeofday=evening" "-n goes before fgfs's own options"
out="$("$FG" board mark 2 problem no strip on the MFD 2>&1)"; has "$out" "problem" "mark a problem with a note"
"$FG" board mark warrior-lesson pass >/dev/null 2>&1
out="$("$FG" board checks 2>&1)"; has "$out" "$((NCHK-2)) to fly, 1 with a problem, 1 passed (not shown" "a pass drops off the list"
has "$out" "note: no strip on the MFD" "note shown"
grep -qF "fly: fgfs-mga --lesson warrior-pattern" <<<"$out" && bad "passed check still listed" || ok "passed check not listed"
out="$("$FG" board checks --all 2>&1)"; has "$out" "fly: fgfs-mga --lesson warrior-pattern" "--all lists it"; has "$out" "passed at $(git -C "$S" rev-parse --short HEAD)" "--all says where it passed"
out="$("$FG" board report 2>&1)"; has "$out" "- Still passed, nothing they cover changed (1): Warrior pattern lesson" "report: held pass in one line"
has "$out" "- Seminole NXi: twin engine strip, radar, flight bag: problem (no strip on the MFD)" "report: problem and note"
has "$out" "- Cabri G2 light on the skids (you watch, no flying): not flown" "report: not flown"
# a file the passed check covers changes: it comes back
PC="$(git -C "$S" rev-parse --short HEAD)"
echo "# changed" >> "$S/launcher/addons/mga-lessons/README.md"; git_q -C "$S" commit -am "lessons change"
out="$("$FG" board checks 2>&1)"; has "$out" "[FLY AGAIN] Warrior pattern lesson" "pass comes back when its files change"; has "$out" "passed at $PC, its files changed since" "says why"
out="$("$FG" board report 2>&1)"; has "$out" "- Warrior pattern lesson: not flown since its files changed (passed at $PC)" "report: fly again"
# a change elsewhere leaves a pass hidden
"$FG" board mark zlin-livery pass >/dev/null 2>&1
echo "# changed" >> "$S/launcher/addons/mga-lessons/README.md"; git_q -C "$S" commit -am "lessons change 2"
out="$("$FG" board checks 2>&1)"; grep -qF "Zlin in MGA paint" <<<"$out" && bad "Zlin back after an unrelated change" || ok "unrelated change keeps a pass hidden"
# a pass the user reported in chat ("confirmed"), with no result on this board
python3 - "$S/launcher/board-checks.json" "$(git -C "$S" rev-parse --short HEAD)" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["confirmed"] = [{"commit": sys.argv[2], "checks": {"c182-livery": 1, "arrow-horn": 99}}]
open(sys.argv[1], "w").write(json.dumps(d, indent=2) + "\n")
PY
git_q -C "$S" commit -am "confirmed"
out="$("$FG" board checks 2>&1)"; grep -qF "182S in MGA paint" <<<"$out" && bad "confirmed pass still listed" || ok "confirmed pass hidden"
has "$out" "Arrow gear-up horn" "confirmed at another rev doesn't count"
"$FG" board mark c182-livery problem paint gone >/dev/null 2>&1
out="$("$FG" board checks 2>&1)"; has "$out" "182S in MGA paint" "a problem since outranks a confirmed pass"
out="$("$FG" board fly 99 2>&1)"; has "$out" "no check '99'" "unknown check refused"
"$FG" board reset >/dev/null 2>&1; out="$("$FG" board checks 2>&1)"; has "$out" "0 with a problem, 1 passed" "reset clears results (a confirmed pass stays)"
# --- guided session (Jan 2 2027, "Bundle the checks"): busy board, lock, update stop, skips, results file, resume
mkdir -p "$T/bin"
printf '#!/bin/bash\necho "fgfs-mga: flying $*"\necho "summary: COM1=124.550 COM2=121.175"\necho "mga-wildlife: test flock 9.1 m/s"\nexit 0\n' > "$T/bin/fake-fgfs-mga"
chmod +x "$T/bin/fake-fgfs-mga"
export FGFS_MGA="$T/bin/fake-fgfs-mga" FGFS_MGA_BOARD_LOCK="$T/board.lock" FGFS_MGA_RESULTS="$T/results.txt"
SESS="python3 $TOOL session"
cp "$(command -v sleep)" "$T/bin/cc1"; "$T/bin/cc1" 30 & CC=$!; sleep 0.3
out="$($SESS --no-update --only kezm-radio-quiet </dev/null 2>&1)"; kill $CC 2>/dev/null; wait $CC 2>/dev/null
has "$out" "a build is running" "session waits while a compile (the kernel build) runs"
exec 9>"$T/board.lock"; flock 9
out="$($SESS --no-update --force --only kezm-radio-quiet 9>&- </dev/null 2>&1)"; flock -u 9; exec 9>&-
has "$out" "is held by another run" "session waits while another run holds the board lock"
# the scratch copy has commits GitHub (its origin) lacks: the session offers the reset, q leaves it alone
H0="$(git -C "$S" rev-parse HEAD)"
out="$(printf 'q\n' | $SESS --force --fresh --only kezm-radio-quiet 2>&1)"
has "$out" "Put the board copy on GitHub's main?" "session offers to put a diverged board copy on GitHub's main"
has "$out" "Nothing was changed" "q leaves the board copy as it was"
[[ "$(git -C "$S" rev-parse HEAD)" == "$H0" ]] && ok "board copy not moved" || bad "board copy moved"
# a 2024.1.8 tree whose launcher check can't run: the rebuild is skipped, so its checks are skipped too
mkdir -p "$HOME/builds/flightgear-2024.1.8/src/GUI"
ans=$'\np\nradio quiet\n\nx\nno birds seen\ns\n'
out="$(printf '%s' "$ans" | $SESS --force --fresh --no-update --no-rebuild --only kezm-radio-quiet,wildlife,aeonwave-atc-voice,santa-plane 2>&1)"
has "$out" "Step 3 of 3: 4 checks" "session lists its checks"
has "$out" "fgfs-mga: flying warrior --lat 32.2091" "session flies a check through fgfs-mga"
has "$out" "skipped: it needs the rebuild" "a check that needs the skipped rebuild is skipped"
R="$(cat "$T/results.txt")"
has "$R" "PASS     KEZM radios" "results: pass"; has "$R" "note: radio quiet" "results: note"
has "$R" "| summary: COM1=124.550 COM2=121.175" "results: the check's own log line"
has "$R" "PROBLEM  Birds where they live" "results: problem"; has "$R" "| mga-wildlife: test flock 9.1 m/s" "results: wildlife line"
has "$R" "SKIPPED  AeonWave sound" "results: rebuild check skipped"; has "$R" "SKIPPED  Santa's plane" "results: skipped by hand"
has "$R" "Rebuild: skipped" "results: says the rebuild was skipped"
out="$(FGFS_MGA_REPO="$S" python3 "$TOOL" report 2>&1)"; has "$out" "Birds where they live: problem (no birds seen)" "session results reach the Board's own results"
# stop part-way, then resume
out="$(printf '\nq\n' | $SESS --force --fresh --no-update --only kezm-radio-quiet,b17-oxygen 2>&1)"
has "$(cat "$T/results.txt")" "Checks: 0 of 2 done" "stopped session: results file still written"
has "$out" "run the same command again to go on" "stopped session says how to go on"
out="$(printf '\n\np\n\n\np\n\n' | $SESS --force --no-update 2>&1)"
has "$out" "stopped with 2 of 2 checks left" "session offers to resume"
has "$(cat "$T/results.txt")" "Checks: 2 of 2 done (2 passed)" "resumed session finishes"
# right after an Update of the same commit, the session doesn't run it again; the due AeonWave library is named
mkdir -p "$HOME/builds/aeonwave"
out="$(printf 'q\n' | FGFS_MGA_REPO="$B" $SESS --force --fresh --no-rebuild --only kezm-radio-quiet 2>&1)"
has "$out" "(not run again)" "session skips an Update that already installed this commit"
has "$out" "the AeonWave library is older than the repo's AeonWave fixes" "session names the AeonWave library rebuild"
rm -rf "$HOME/builds/aeonwave"
# the bundled queue exists, in the check list, and adds nothing unknown
python3 - "$REPO/launcher/board-checks.json" <<'PY' && ok "session queue names real checks" || bad "session queue"
import json, sys
d = json.load(open(sys.argv[1])); ids = {c["id"] for c in d["checks"]}
q = d["session"]["checks"]; assert q and len(q) == len(set(q)) and set(q) <= ids, set(q) - ids
PY
unset FGFS_MGA FGFS_MGA_BOARD_LOCK FGFS_MGA_RESULTS
unset FGFS_MGA_REPO
# --- check file: ids unique, every check flies through known fgfs-mga words
python3 - "$REPO" <<'PY' && ok "board-checks.json is well formed" || bad "board-checks.json"
import json, sys
c = json.load(open(sys.argv[1] + "/launcher/board-checks.json"))["checks"]
assert len({x["id"] for x in c}) == len(c)
for x in c:
    assert set(x) >= {"id", "rev", "title", "args", "look", "from"} and x["look"] and isinstance(x["rev"], int)
    # FlightGear ignores a time of day it doesn't know (Dec 17: "night" left the sky in daylight)
    for a in x["args"]:
        if a.startswith("--timeofday="):
            assert a.split("=", 1)[1] in {"real", "dawn", "morning", "noon", "afternoon", "dusk", "evening", "midnight"}, a
    if "watch" in x:
        import os
        assert os.path.isfile(os.path.join(sys.argv[1], x["watch"][0])), x["watch"]
PY
out="$("$FG" board fly cabri -n 2>&1)"; has "$out" "hover_check.py 5502 1543 cw" "Cabri check runs its helper beside the sim"
has "$out" "--telnet=5502" "Cabri check opens the helper's port"

# --- window, if Qt for Python is here
if python3 -c 'import PySide6' 2>/dev/null || python3 -c 'import PyQt5' 2>/dev/null; then
  out="$(QT_QPA_PLATFORM=offscreen FGFS_MGA_BOARD_TEST=1 python3 "$TOOL" 2>&1)"; rc=$?
  [[ $rc -eq 0 ]] && ok "Board window builds (offscreen)" || { bad "Board window"; echo "$out" | tail -5; }
else
  echo "SKIP  Board window (no PySide6 or PyQt5)"
fi

echo; echo "$pass passed, $fail failed"
[[ $fail -eq 0 ]]
