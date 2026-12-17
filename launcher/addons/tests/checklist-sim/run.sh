#!/usr/bin/env bash
# In-sim check of the Ctrl-K checklist ties, headless (Xvfb). For each tied line whose condition
# reads only controls (controls/* or sim/model/*), the driver add-on sets values that should
# make it go green and checks the condition FlightGear evaluates. Read-only for your FG_HOME:
# each run uses a fresh one under $TMPDIR.
#
#   bash run.sh AIRCRAFT_ROOT ID [CHECKLIST_ID]
#     AIRCRAFT_ROOT  folder holding the aircraft folders (--fg-aircraft)
#     ID             aircraft id (--aircraft)
#     CHECKLIST_ID   checklist file to test if it isn't ID.xml (older copies use other ids,
#                    e.g. J3Cub for PA-18, G-164A for G-164)
# Needs fgfs (2020.3 or later), xvfb-run, dbus-run-session. Prints "CKTEST DONE pass=N fail=N skip=N";
# exit 1 on any fail. Lines a model can't tie (missing property) are pruned by the add-on and skipped.
set -u
root="$1"; id="$2"; cid="${3:-$2}"
here="$(cd "$(dirname "$0")" && pwd)"; addon="$(cd "$here/../../mga-checklist" && pwd)"
fgfs="${FGFS:-$(command -v fgfs || echo /usr/games/fgfs)}"
H="$(mktemp -d)"; trap 'rm -rf "$H"' EXIT
mkdir -p "$H/addon"; cp -r "$addon"/. "$H/addon/"
[[ "$cid" != "$id" ]] && cp "$H/addon/checklists/$cid.xml" "$H/addon/checklists/$id.xml"
mkdir -p "$H/home"; python3 "$here/make_spec.py" "$H/addon/checklists/$id.xml" "$H/home/ckspec.xml"
export FG_HOME="$H/home"
timeout 400 dbus-run-session xvfb-run -a -s "-screen 0 1024x768x24" "$fgfs" \
  --fg-aircraft="$root" --aircraft="$id" --airport=KEZM --disable-terrasync --disable-sound \
  --disable-real-weather-fetch --disable-ai-traffic --addon="$H/addon" --addon="$here/driver" \
  --log-level=info --prop:/sim/rendering/shaders/quality-level=0 > "$H/fg.log" 2>&1 &
pid=$!
for _ in $(seq 1 130); do sleep 3; grep -aq "CKTEST DONE\|CKTEST no spec" "$H/fg.log" && break; done
kill "$pid" 2>/dev/null; pkill -f -- "--addon=$here/driver" 2>/dev/null; wait "$pid" 2>/dev/null
grep -a "CKTEST\|tied lines tick by hand" "$H/fg.log" | sed 's/^ *[0-9.]* \[[A-Z]*\]:nasal *//'
grep -aq "CKTEST DONE pass=[0-9]* fail=0" "$H/fg.log"
