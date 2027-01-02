#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2016  # test helpers use a && b || c on purpose
# Mock-board test: fake HOME laid out like the board's audit output, fake fgfs that prints its args.
# Usage: bash tests/test.sh   (from the flightgear-launcher folder; run build.sh first)
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; export PATH="$HOME/.local/bin:/usr/bin:/bin"
# trees are always on (Jan 1 2027); with them already planted a launch doesn't fetch tiles (no network in tests)
mkdir -p "$HOME/.cache/fgfs-mga/buildings"; echo "# trees around 32.205 -83.129 3.0 km" > "$HOME/.cache/fgfs-mga/buildings/lidar-trees.csv"
export FGFS_MGA_NO_LIDAR=1   # never pip-install the lidar reader from a test run
FAIL=0; N=0
ok()   { N=$((N+1)); echo "PASS  $*"; }
bad()  { N=$((N+1)); echo "FAIL  $*"; FAIL=1; }
has()  { grep -qF -- "$2" <<<"$1" && ok "$3" || { bad "$3"; echo "----- output:"; echo "$1" | head -60; }; }
hasnt(){ grep -qF -- "$2" <<<"$1" && { bad "$3"; echo "$1" | head -60; } || ok "$3"; }
snap() { find "$HOME" -exec stat -c '%n %s %Y' {} + 2>/dev/null | sort | md5sum; }

# ---- fake board (from the Nov 21 audit) ----
mk_fgfs() { mkdir -p "$(dirname "$1")"; printf '#!/bin/bash\necho "FGFS(%s) FG_HOME=$FG_HOME LD=${LD_LIBRARY_PATH:-}"; for a in "$@"; do echo "ARG $a"; done\n' "$2" > "$1"; chmod +x "$1"; }
mk_fgfs "$HOME/builds/flightgear/build/src/Main/fgfs" source
mk_fgfs "$HOME/builds/flightgear/build-aeonwave/src/Main/fgfs" aeon-build
mk_fgfs "$HOME/builds/flightgear-aeonwave-prefix/bin/fgfs" aeon-prefix
mkdir -p "$HOME/builds/flightgear-aeonwave-prefix/lib"
mkdir -p "$HOME/builds/aeonwave-fixed-prefix/lib/aarch64-linux-gnu"
mk_fgfs "$T/sys/fgfs" system
R="$HOME/.fgfs/fgdata_2024_1"; mkdir -p "$R/Scenery" "$R/Protocol" "$HOME/.fgfs/TerraSync"
touch "$R/Protocol/fg_telemetry_out.xml"
for a in ATCChatter SpokenATC SpokenGCA PAR Logbook; do mkdir -p "$R/Addons/$a"; printf '<identifier type="string"> org.fg.%s</identifier>\n' "$a" > "$R/Addons/$a/addon-metadata.xml"; done
mkdir -p "$HOME/.fgfs/Addons/Logbook-v2.1.0"; echo '<identifier>org.fg.Logbook</identifier>' > "$HOME/.fgfs/Addons/Logbook-v2.1.0/addon-metadata.xml"
for a in landing_rate which-runway mga-logbook mga-lessons mga-gtn mga-lightbar; do mkdir -p "$HOME/.fgfs/FlightGear-2024.1-Addons-MGA/$a"; echo "<identifier>org.fg.$a</identifier>" > "$HOME/.fgfs/FlightGear-2024.1-Addons-MGA/$a/addon-metadata.xml"; done
mkdir -p "$HOME/.fgfs/fgfs-mga-addons/mga-launcher-extras"
echo '<identifier>org.cosmicindustries.mga-launcher-extras</identifier>' > "$HOME/.fgfs/fgfs-mga-addons/mga-launcher-extras/addon-metadata.xml"
mkdir -p "$HOME/.fgfs/FlightGear" "$HOME/.fgfs/Scenery-Addons/Orthophotos"
printf '[General]\nx=1\n\n[addon-modules]\n1\\enable=true\n1\\path=%s\n2\\enable=false\n2\\path=%s\nsize=2\n' "$HOME/.fgfs/Addons/Logbook-v2.1.0" "$R/Addons/PAR" > "$HOME/.fgfs/FlightGear/FlightGear_2024.1.ini"
mkdir -p "$R/Addons/RedGriffinATC/trunk"; touch "$R/Addons/RedGriffinATC/trunk/addon-metadata.xml"
A="$HOME/.fgfs/Aircraft"
mkdir -p "$A/PA28" "$A/R44" "$A/R22" "$A/SenecaII" "$A/Cessna337"
touch "$A/PA28/PA28-161-160-set.xml" "$A/PA28/PA28-161-180-set.xml" "$A/R44/raven-set.xml" \
      "$A/R22/R22-set.xml" "$A/SenecaII/SenecaII-set.xml" "$A/Cessna337/Cessna337-set.xml"
mkdir -p "$A/Cosmic-FAXX" "$A/Cosmic-YFQ44"; touch "$A/Cosmic-FAXX/faxx-set.xml" "$A/Cosmic-YFQ44/fury-set.xml"
# a plane installed from the launcher's Aircraft page (package catalog), with no link in $A
CAT="$A/org.flightgear.fgaddon.stable_2024"; mkdir -p "$CAT/Aircraft/J3Cub"; touch "$CAT/catalog.xml" "$CAT/Aircraft/J3Cub/PA-18-set.xml"
B="$HOME/.local/bin"; AP="$HOME/.local/share/applications"; DT="$HOME/Desktop"; DL="$HOME/Downloads"
mkdir -p "$B" "$AP" "$DT" "$DL"
cat > "$B/fgfs-mga-training" <<'EOF'
#!/usr/bin/env bash
# fgfs-mga-training - MGA training launcher for Rock 5B
# Drop this at ~/.local/bin/fgfs-mga-training and chmod +x
FGFS=/home/radxa/builds/flightgear/build/src/Main/fgfs
ADDONS=/home/radxa/.fgfs/fgdata_2024_1/Addons
ARGS=(
    --airport=KEZM
    --aircraft=PA28-161-160
    --timeofday=noon
    --addon="${ADDONS}/ATCChatter"
)
echo "ORIGINAL TRAINING $*"
EOF
cat > "$B/fgfs-mga-training-aeonwave" <<'EOF'
#!/usr/bin/env bash
BIN="${FG_TEST_BIN:-$HOME/builds/flightgear-aeonwave-prefix/bin/fgfs}"
#  --help|-h) echo 'Usage: fgfs-mga-training [balanced|performance|low] [extra fgfs options]'; exit 0 ;;
echo "ORIGINAL AEONWAVE $*"
EOF
printf '#!/bin/bash\n# fgfs-mga-fleet <type>\nBASE="$HOME/.local/bin/fgfs-mga-training"\necho old fleet\n' > "$B/fgfs-mga-fleet"
for n in fg-rock5b flightgear-edited-openal fgfs-mga-controller-setup fgfs-mga-training-event-input fgfs-mga-update fgfs-mga-scenery-fleet-audit aeonwave-output-test; do
  printf '#!/bin/bash\n# uses fgfs\necho "TOOL %s $*"\n' "$n" > "$B/$n"
done
# the joystick test calls the training launcher by its old name
printf '#!/bin/bash\n# uses fgfs\nfgfs-mga-training fast\necho "TOOL fgfs-mga-joystick-test $*"\n' > "$B/fgfs-mga-joystick-test"
echo old > "$B/fgfs-mga-training.bak"; echo old > "$B/fgfs-mga-training.bak-joystick-20261019-084927"
chmod +x "$B"/*
printf '[Desktop Entry]\nName=FlightGear - Edited OpenAL Build\nExec=%s/flightgear-edited-openal\n' "$B" > "$AP/flightgear-edited-openal.desktop"
printf '[Desktop Entry]\nName=FlightGear MGA Source Updater\nExec=%s/fgfs-mga-update build\n' "$B" > "$AP/flightgear-mga-source-updater.desktop"
printf '[Desktop Entry]\nName=FlightGear MGA Controller Setup\nExec=%s/fgfs-mga-controller-setup\n' "$B" > "$DT/FlightGear MGA Controller Setup.desktop"
printf '#!/bin/bash\n--airport=KCON\n--aircraft=R44\nfgfs\n' > "$DL/fgfs-mga-training"
for n in fg_aeonwave_3124_compat_build.sh fg_aircraft_sweeper.py patch_launcher_live_weather.py fg_weather_in.xml cosmicindustries.github.io-1792846064701.log; do echo x > "$DL/$n"; done

cd "$ROOT" || exit 1
for f in src/fgfs-mga src/install-body.sh install-fgfs-mga.sh fgfs-audit.sh archive-downloads.sh build.sh; do bash -n "$f" && ok "bash -n $f" || bad "bash -n $f"; done
SC="$(PATH="$PATH:/usr/local/bin" command -v shellcheck || true)"
if [[ -n "$SC" ]]; then "$SC" src/fgfs-mga src/install-body.sh build.sh tests/test.sh && "$SC" -s bash archive-downloads.sh && ok "shellcheck clean" || bad "shellcheck"; fi

# ---- audit (read-only) ----
before="$(snap)"
out="$(bash fgfs-audit.sh 2>&1)"
has "$out" "SCRIPT    $B/fg-rock5b" "audit lists fg-rock5b"
has "$out" "fgfs-mga-training.bak-joystick" "audit lists .bak launchers"
has "$out" "flightgear-edited-openal.desktop" "audit lists .desktop entry"
has "$out" "flightgear-aeonwave-prefix/bin/fgfs" "audit lists fgfs builds"
[[ "$before" == "$(snap)" ]] && ok "audit changed nothing" || bad "audit changed files"

# ---- installer dry runs change nothing ----
out="$(bash install-fgfs-mga.sh --dry-run 2>&1)"
has "$out" "aircraft=PA28-161-160 airport=KEZM" "installer reads live launcher defaults"
has "$out" "make it run: fgfs-mga gui" "dry run plans fg-rock5b -> gui"
out="$(bash install-fgfs-mga.sh --dry-run --tidy 2>&1)"; has "$out" "DRY RUN" "tidy dry run"
[[ "$before" == "$(snap)" ]] && ok "dry runs changed nothing" || bad "dry run changed files"

# ---- install, piped the way a paste arrives ----
out="$(bash < install-fgfs-mga.sh 2>&1)"
has "$out" "Installed $B/fgfs-mga" "install"
has "$out" "fgfs-mga-training-aeonwave ; it now runs: fgfs-mga --build aeonwave" "aeonwave launcher shim"
has "$out" "fgfs-mga-update ; it now runs: fgfs-mga update" "tool shim"
bk="$(ls -d "$HOME"/.local/share/fgfs-mga/backup-*)"
[[ -f "$bk/fgfs-mga-training" && -f "$bk/fg-rock5b" && -f "$HOME/.local/share/fgfs-mga/tools/fg-rock5b" ]] && ok "backups and tool copies" || bad "backups"
grep -q 'DEFAULT_AIRCRAFT="PA28-161-160"' "$HOME/.config/fgfs-mga/config" && ok "config default aircraft" || bad "config aircraft"
echo "FGFS_BIN_SYSTEM=\"$T/sys/fgfs\"" >> "$HOME/.config/fgfs-mga/config"

# ---- launcher ----
out="$(fgfs-mga -n 2>&1)"
has "$out" "--aircraft=PA28-161-160" "default aircraft from old launcher"
has "$out" "--airport=KEZM" "airport KEZM"
has "$out" "RedGriffinATC/trunk" "nested add-on found"
has "$out" "Addons/Logbook-v2.1.0" "newer Logbook picked"; hasnt "$out" "fgdata_2024_1/Addons/Logbook" "only one Logbook"
has "$out" "Addons-MGA/which-runway" "MGA add-on loaded"
has "$out" "Addons-MGA/mga-lessons" "lessons add-on loaded by default"; hasnt "$out" "mga-lessons/autostart" "no lesson unless asked"
has "$out" "Addons-MGA/mga-gtn" "GTN nav/com add-on loaded by default"
has "$out" "Addons-MGA/mga-lightbar" "ag lightbar add-on loaded by default"
has "$out" "fgfs-mga-addons/mga-launcher-extras" "launcher extras loaded from their separate install root"
has "$out" "no-event-input=false" "event input on"; has "$out" "photoscenery/enabled=true" "photoscenery on"
has "$out" "fg-scenery=$HOME/.fgfs/Scenery-Addons:" "photoscenery path first"; hasnt "$out" "sound/device-name=" "no empty device option (fgfs stops at --prop:x=)"
# student pilot for the Logbook: callsign + property, mga-logbook loads before Logbook
out="$(fgfs-mga -n 2>&1)"
hasnt "$out" "--callsign=" "no pilot set: callsign left alone"
has "$out" "/sim/mga-logbook/home-base=KEZM" "home base passed for the logbook"
lb="$(grep -n 'Addons-MGA/mga-logbook' <<<"$out" | head -n1 | cut -d: -f1)"; lg="$(grep -n 'Addons/Logbook-v2.1.0' <<<"$out" | head -n1 | cut -d: -f1)"
[[ -n "$lb" && -n "$lg" && "$lb" -lt "$lg" ]] && ok "mga-logbook loads before Logbook" || bad "mga-logbook order ($lb vs $lg)"
out="$(fgfs-mga --pilot "Austin U" -n 2>&1)"
has "$out" "--callsign=Austin\\ U" "--pilot sets the callsign the Logbook records"
has "$out" "/sim/mga-logbook/pilot=Austin\\ U" "--pilot passed to mga-logbook"
out="$(fgfs-mga --pilot=Austin --callsign=N123MG -n 2>&1)"
hasnt "$out" "--callsign=Austin" "a --callsign given by hand wins"; has "$out" "--callsign=N123MG" "hand callsign passed"
out="$(fgfs-mga --help 2>&1)"; has "$out" "Settings live in" "help prints to the end of the header"; has "$out" "--pilot NAME" "help lists --pilot"
LBDB="$T/logbook.sqlite"
python3 - "$LBDB" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute('CREATE TABLE logbooks (id INTEGER PRIMARY KEY, date TEXT, time TEXT, aircraft TEXT, variant TEXT, aircraft_type TEXT, callsign TEXT, "from" TEXT, "to" TEXT, landing INTEGER, crash INTEGER, day REAL, night REAL, instrument REAL, multiplayer REAL, swift REAL, duration REAL, distance REAL, fuel REAL, max_alt REAL, note TEXT)')
rows = [("PA28", "PA28-161-160", "ga-single", "Austin", "KEZM", "KEZM", 1, None, 1.0, 0.5, 0.0, 1.5),
        ("SenecaII", "PA44-180", "ga-multi", "Austin", "KEZM", "KMCN", 1, None, 0.8, 0.0, 0.3, 0.8),
        ("R22", "R22", "heli", "Austin", "KMCN", "KEZM", 1, None, 0.4, 0.0, 0.0, 0.4),
        ("PA28", "PA28-161-160", "ga-single", "Dana", "KEZM", "", None, 1, 0.2, 0.0, 0.0, 0.2)]
for a, v, t, cs, f, to, ld, cr, d, n, i, dur in rows:
    c.execute('INSERT INTO logbooks (aircraft, variant, aircraft_type, callsign, "from", "to", landing, crash, day, night, instrument, duration) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)', (a, v, t, cs, f, to, ld, cr, d, n, i, dur))
c.execute("UPDATE logbooks SET date = '2026-12-24', time = '09:00' WHERE id = 1")
c.commit()
PY
PHOTOS="$T/photos.jsonl"
cat > "$PHOTOS" <<'JS'
{"schema":"mga-career-photo/1","real_local":"2026-12-24 09:48:20","subject":"Bigfoot","grade":"clear","range_ft":240,"airport":"KEZM","aircraft":"PA28-161-160","pilot":"Austin","file":"photos/2026-12-24_094820-bigfoot-clear.png"}
{"schema":"mga-career-photo/1","real_local":"2026-12-24 14:10:00","subject":"Bigfoot (the creepy one)","grade":"blurry","range_ft":900,"airport":"","lat":32.2,"lon":-83.1,"aircraft":"PA28-161-160","pilot":"Austin","file":null}
{"schema":"mga-career-photo/1","real_local":"2026-12-24 09:50:00","subject":"Bigfoot","grade":"clear","range_ft":300,"airport":"KEZM","aircraft":"PA28-161-160","pilot":"Dana","file":null}
JS
out="$(fgfs-mga logbook --db "$LBDB" --pilot Austin --photos "$PHOTOS" 2>&1)"
has "$out" "Photos: 2" "logbook lists the pilot's career photos"
has "$out" "Flight 2026-12-24 09:00 PA28-161-160 KEZM to KEZM:" "photo filed under the flight it was taken on"
has "$out" "Bigfoot, clear photo from 240 ft, at KEZM" "photo line says what, how good, how far, where"
has "$out" "photos/2026-12-24_094820-bigfoot-clear.png" "photo line gives the picture"
has "$out" "Not on a logged flight" "ground photo listed apart"
has "$out" "32.2000, -83.1000" "photo off an airport gives its position"
out="$(fgfs-mga logbook --db "$T/none.sqlite" --photos "$PHOTOS" --all 2>&1)"
has "$out" "No Logbook flights yet" "photos listed with no Logbook yet"; has "$out" "Photos: 3" "all pilots' photos"
out="$(fgfs-mga warrior --career-test -n 2>&1)"
has "$out" "/sim/mga-career/profile=test" "--career-test keeps a separate test career"
out="$(fgfs-mga logbook --db "$LBDB" --pilot Austin 2>&1)"
has "$out" "Logbook, pilot Austin: 3 flights, 2.7 h (day 2.2, night 0.5, instrument 0.3), 3 landings" "logbook totals for one pilot"
has "$out" "Home base KEZM: 2 flights from it, 2.3 h, 2 landings at it" "logbook home-base totals"
has "$out" "ga-single" "logbook by aircraft type"; has "$out" "PA44-180" "logbook by aircraft"
out="$(fgfs-mga logbook --db "$LBDB" --all --home kmcn 2>&1)"
has "$out" "all pilots: 4 flights, 2.9 h" "logbook totals for everyone"; has "$out" ", 1 crashed" "crash counted"
has "$out" "Home base KMCN: 1 flights from it, 0.4 h, 1 landings at it" "--home picks another base"
out="$(fgfs-mga logbook --db "$LBDB" --pilot Nobody 2>&1)"; has "$out" "pilots in this logbook: Austin, Dana" "unknown pilot lists who is logged"
out="$(fgfs-mga logbook --db "$T/none.sqlite" 2>&1)"; has "$out" "no Logbook database yet" "missing logbook explained"
before_lb="$(sha256sum < "$LBDB")"; fgfs-mga logbook --db "$LBDB" >/dev/null 2>&1; [[ "$before_lb" == "$(sha256sum < "$LBDB")" ]] && ok "logbook report is read-only" || bad "logbook report changed the database"
out="$(fgfs-mga --lesson warrior-pattern -n 2>&1)"; has "$out" "--prop:/sim/mga-lessons/autostart=warrior-pattern" "--lesson starts a lesson"
out="$(fgfs-mga --lesson=straight-and-level seminole -n 2>&1)"; has "$out" "--prop:/sim/mga-lessons/autostart=straight-and-level" "--lesson=ID form"
out="$(fgfs-mga --lesson 2>&1)"; has "$out" "--lesson needs a value" "--lesson without an id"
out="$(OPENAL_DEVICE_TEST=1 fgfs-mga --prop:/sim/foo= -n 2>&1)"; has "$out" "left out --prop:/sim/foo" "empty --prop is dropped with a warning"; hasnt "$out" "/sim/foo= " "and not passed"; hasnt "$out" "/sim/foo= \\" "and not passed (line form)"
out="$(fgfs-mga --launcher -n 2>&1)"
hasnt "$out" "Logbook" "launcher window's add-on not doubled"; has "$out" "Addons/PAR" "disabled launcher add-on still passed"
has "$out" "SpokenATC" "other add-ons passed with --launcher"
hasnt "$out" "--aircraft=" "launcher window: its own aircraft pick isn't overridden"
hasnt "$out" "--aircraft-dir=" "launcher window: no aircraft folder forced"
out="$(fgfs-mga warrior --launcher -n 2>&1)"; has "$out" "--aircraft=PA28-161-160" "launcher window with a named plane preselects it"
out="$(fgfs-mga demo 2>&1)"; has "$out" "catapult" "demo with no name lists the demos"
# A carrier demo must not inherit KEZM as a second, conflicting location.
rm -rf "$HOME/.fgfs/Scenarios"
before="$(snap)"
out="$(fgfs-mga demo trap fury -n 2>&1)"
has "$out" "--aircraft=fury" "demo trap fury picks the Fury"
has "$out" "--carrier=USS\\ Nimitz" "demo trap targets the configured Nimitz scenario"
has "$out" "--carrier-position=FLOLS" "demo trap uses the FLOLS arrival position"
has "$out" "--in-air" "demo trap starts airborne behind the carrier"
hasnt "$out" "--airport=KEZM" "demo trap does not combine an airport with its carrier start"
hasnt "$out" "--parkpos=cat-1" "demo trap does not combine an in-air start with catapult parking"
has "$out" "--ai-scenario=cosmic-carrier-live" "demo trap restores the live carrier scenario on reset"
has "$out" "--prop:/sim/cosmic/demo=trap" "demo trap sets the demo property"
[[ "$before" == "$(snap)" && ! -e "$HOME/.fgfs/Scenarios" ]] && ok "carrier demo dry-run changes nothing" || bad "carrier demo dry-run created scenario state"

# Explicit location inputs suppress the default KEZM airport, in either flag form.
out="$(fgfs-mga --lat=32.2 --lon=-82.8 -n 2>&1)"
has "$out" "--lat=32.2" "explicit latitude is passed through"
has "$out" "--lon=-82.8" "explicit longitude is passed through"
hasnt "$out" "--airport=KEZM" "explicit coordinates suppress the default airport"
# An explicit airport is retained, while explicit land mode uses the default airport.
out="$(fgfs-mga --airport=KJAX -n 2>&1)"
has "$out" "--airport=KJAX" "explicit airport is passed through"
hasnt "$out" "--airport=KEZM" "explicit airport suppresses default airport"
out="$(fgfs-mga fury --no-carrier -n 2>&1)"
has "$out" "--airport=KEZM" "no-carrier mode uses the default airport"

out="$(fgfs-mga --lat 32.2 --lon -82.8 -n 2>&1)"
has "$out" "--lat=32.2" "separate latitude option becomes --lat=32.2 (fgfs hung on \"--lat 32.2\")"; has "$out" "--lon=-82.8" "separate longitude option becomes --lon=-82.8"
has "$out" "32.2" "separate latitude value is preserved"
has "$out" "--lon" "separate longitude option is preserved"
has "$out" "-82.8" "separate longitude value is preserved"
hasnt "$out" "--airport=KEZM" "separate coordinates suppress the default airport"
out="$(fgfs-mga demo catapult -n 2>&1)"; has "$out" "--parkpos=cat-1" "demo catapult starts on catapult 1"; has "$out" "--aircraft=faxx" "demo defaults to the F/A-XX"
# The launcher window's Demos page dry-runs `fgfs-mga demo NAME JET --dry-run` and starts the demo only if it passes.
fgfs-mga demo catapult faxx --dry-run >/dev/null 2>&1 && ok "Demos page check passes for an installed jet" || bad "Demos page check failed for the F/A-XX"
out="$(fgfs-mga demo walker sr72 --dry-run 2>&1)"; rc=$?
(( rc != 0 )) && ok "Demos page check fails for a jet that isn't installed" || bad "Demos page check passed without the SR-72"
[[ -n "$(tail -n 1 <<<"$out")" ]] && ok "and its last line says why ($(tail -n 1 <<<"$out"))" || bad "no reason on the last line"
SO="$HOME/.local/share/fgfs-mga/sky-overlay"; mkdir -p "$SO/Shaders"; : > "$SO/Shaders/skydome-ALS.frag"
echo "2024.1.7" > "$R/version"; echo "2024.1.7" > "$SO/fgdata-version"
out="$(fgfs-mga -n 2>&1)"; has "$out" "--data=$SO" "sky overlay passed when made from this fgdata"
out="$(fgfs-mga --no-sky -n 2>&1)"; hasnt "$out" "--data=" "--no-sky leaves the sky overlay out"
: > "$SO/mga-satellites.nas"; : > "$SO/satellites.py"; : > "$SO/mga-globe.nas"
out="$(fgfs-mga --no-live-sky -n 2>&1)"; has "$out" "/nasal/mgaglobe/file=$SO/mga-globe.nas" "Earth globe module passed with the sky overlay (live data or not)"
out="$(fgfs-mga -n 2>&1)"; has "$out" "/nasal/mgasats/file=$SO/mga-satellites.nas" "satellites module passed with the sky overlay"
has "$out" "/environment/mga-satellites/file=$HOME/.fgfs/Export/mga-satellites.txt" "and the element file under FG_HOME (Nasal may read there)"
out="$(fgfs-mga --no-satellites -n 2>&1)"; hasnt "$out" "mgasats" "--no-satellites leaves the satellites out"
out="$(fgfs-mga --no-live-sky -n 2>&1)"; hasnt "$out" "mgasats" "--no-live-sky leaves the satellites out too"
: > "$SO/mga-winds.nas"; : > "$SO/winds-aloft.py"
out="$(fgfs-mga -n 2>&1)"; has "$out" "/nasal/mgawinds/file=$SO/mga-winds.nas" "NOAA winds aloft module passed with the sky overlay"
has "$out" "/environment/mga-winds/file=$HOME/.fgfs/Export/mga-winds-aloft.txt" "and the winds file under FG_HOME"
out="$(fgfs-mga --no-winds-aloft -n 2>&1)"; hasnt "$out" "mgawinds" "--no-winds-aloft leaves NOAA winds out"
out="$(fgfs-mga --no-live-sky -n 2>&1)"; has "$out" "mgawinds" "--no-live-sky keeps the winds (weather, not sky data)"
out="$(fgfs-mga --no-sky -n 2>&1)"; hasnt "$out" "mgawinds" "--no-sky leaves them out with the overlay"
rm -f "$SO/mga-satellites.nas" "$SO/satellites.py" "$SO/mga-globe.nas" "$SO/mga-winds.nas" "$SO/winds-aloft.py"
echo "2024.1.6" > "$SO/fgdata-version"
out="$(fgfs-mga -n 2>&1)"; hasnt "$out" "--data=" "sky overlay from another fgdata version left out"; has "$out" "sky overlay left out" "and says so"
rm -rf "$SO" "$R/version"
out="$(fgfs-mga --input off --no-photoscenery -n 2>&1)"; has "$out" "no-event-input=true" "input off"; hasnt "$out" "photoscenery/enabled" "no-photoscenery"
out="$(fgfs-mga -n 2>&1)"; has "$out" "no 2024.1.7 build" "missing 2024.1.7 build: warns"; has "$out" "flightgear/build/src/Main/fgfs" "and falls back to the older build"
mk_fgfs "$HOME/builds/flightgear-2024.1.7/build/src/Main/fgfs" new-source; mk_fgfs "$HOME/builds/flightgear-2024.1.7/build-aeonwave/src/Main/fgfs" new-aeon
out="$(fgfs-mga -n 2>&1)"; has "$out" "flightgear-2024.1.7/build/src/Main/fgfs" "2024.1.7 is the default build"
out="$(fgfs-mga --aeonwave -n 2>&1)"; has "$out" "flightgear-2024.1.7/build-aeonwave/src/Main/fgfs" "2024.1.7 AeonWave is the default AeonWave build"
out="$(fgfs-mga --aeonwave --old -n 2>&1)"; has "$out" "flightgear-aeonwave-prefix/bin/fgfs" "--old goes back to the older AeonWave build"
out="$(fgfs-mga --old -n 2>&1)"; has "$out" "flightgear/build/src/Main/fgfs" "--old goes back to the older build"
# --next: plain FlightGear next with its own FGData, no add-ons, GL raised for the Mali (flightgear-next/)
out="$(fgfs-mga --next -n 2>&1)"; has "$out" "no FlightGear next build" "--next without the build: says how to build it"
NX="$HOME/builds/fg-next"; mk_fgfs "$NX/prefix/bin/fgfs" next; mkdir -p "$NX/fgdata/Aircraft/ufo"; echo 2024.2.0 > "$NX/fgdata/version"; touch "$NX/fgdata/Aircraft/ufo/ufo-set.xml"
out="$(fgfs-mga --next -n 2>&1)"
has "$out" "fg-next/prefix/bin/fgfs" "--next runs the FlightGear next build"; has "$out" "--fg-root=$NX/fgdata" "--next uses FGData next"
has "$out" "--aircraft=ufo" "--next flies the UFO by default"; hasnt "$out" "--addon=" "--next loads no add-ons"
out="$(fgfs-mga --next warrior -n 2>&1)"; has "$out" "--aircraft=PA28-161-160" "--next keeps a named aircraft"
out="$(fgfs-mga --next 2>&1)"; has "$out" "FGFS(next)" "--next starts the next build"

# ---- radios tuned from apt.dat (Red Griffin ATC needs a station on COM1/COM2) ----
printf '%s\n' "1000 Version" "1      304 0 1 KEZM HEART OF GEORGIA RGNL" "50 11942 AWOS 3" "51 12300 CTAF/UNICOM" \
  "55 11960 ATLANTA APP/DEP" "55 12420 ATLANTA APP/DEP" "1    1000 1 0 KMCN MIDDLE GEORGIA RGNL" "1050 126575 ATIS" \
  "1054 119300 TWR" "1053 121900 GND" "1055 119600 APP" "99" | gzip > "$R/Airports-apt.tmp"; mkdir -p "$R/Airports"; mv "$R/Airports-apt.tmp" "$R/Airports/apt.dat.gz"
out="$(fgfs-mga -n 2>&1)"; has "$out" "--com1=123.000" "COM1 tuned to KEZM CTAF"; has "$out" "--com2=119.600" "COM2 tuned to KEZM approach"; has "$out" "COM1=123.000 COM2=119.600" "radios in summary"
out="$(fgfs-mga --airport KMCN -n 2>&1)"; has "$out" "--com1=119.300" "new-format apt.dat: tower first"; has "$out" "--com2=119.600" "new-format apt.dat: approach"
has "$out" "standby-mhz=126.575" "ATIS on COM2 standby, not playing"; hasnt "$out" "--com2=126.575" "ATIS never on COM2 active (FlightGear repeats it forever)"
printf '%s\n' "1000 Version" "1    999 0 1 KXGT GROUND AND AWOS ONLY" "1050 119425 AWOS 3" "1054 124550 TWR" "1053 121175 GND" "99" | gzip > "$R/Airports-apt.tmp"; mv "$R/Airports-apt.tmp" "$R/Airports/apt.dat.gz"
out="$(fgfs-mga --airport KXGT -n 2>&1)"; has "$out" "--com2=121.175" "no approach: COM2 on ground"; has "$out" "standby-mhz=119.425" "AWOS on COM2 standby"; hasnt "$out" "--com2=119.425" "AWOS not on COM2 active"
printf '%s\n' "1000 Version" "1      304 0 1 KEZM HEART OF GEORGIA RGNL" "50 11942 AWOS 3" "51 12300 CTAF/UNICOM" \
  "55 11960 ATLANTA APP/DEP" "55 12420 ATLANTA APP/DEP" "1    1000 1 0 KMCN MIDDLE GEORGIA RGNL" "1050 126575 ATIS" \
  "1054 119300 TWR" "1053 121900 GND" "1055 119600 APP" "99" | gzip > "$R/Airports-apt.tmp"; mv "$R/Airports-apt.tmp" "$R/Airports/apt.dat.gz"
out="$(fgfs-mga --no-tune -n 2>&1)"; hasnt "$out" "--com1=" "--no-tune leaves radios alone"
out="$(fgfs-mga --com1=122.8 -n 2>&1)"; hasnt "$out" "--com1=123.000" "own --com1 wins"; has "$out" "--com1=122.8" "own --com1 passed"
before="$(snap)"; fgfs-mga -n >/dev/null 2>&1; [[ "$before" == "$(snap)" ]] && ok "radio lookup in a dry run writes no cache" || bad "dry run wrote the radio cache"
# ---- fgfs-mga's own airport data (world/airports): KEZM taxiways, ramp spots, real tower/ground ----
MS="$HOME/.fgfs/fgfs-mga-scenery"; mkdir -p "$MS/Airports/K/E/Z" "$MS/NavData/apt"; printf '%s\n' '<groundnet><parkingList>' '<Parking index="0" type="ga" name="GA1" lat="N32 12.8" lon="W83 7.5"/>' \
  '<Parking index="1" type="ga" name="New Ramp Start 97" lat="N32 12.8" lon="W83 7.5"/>' '</parkingList></groundnet>' > "$MS/Airports/K/E/Z/KEZM.groundnet.xml"
printf '%s\n' I "1200 Version" "1    304 0 0 KEZM Heart of Georgia Regl" "1050 119425 AWOS 3" "1054 124550 Tower" \
  "1053 121175 Ground" "1055 124200 ATLANTA APP/DEP" "99" > "$MS/NavData/apt/fgfs-mga-KEZM.dat"
out="$(fgfs-mga -n 2>&1)"; has "$out" "--fg-scenery=$MS:" "own airport data first in the scenery list"
has "$out" "--com1=124.550" "COM1 tuned to the real KEZM tower/CTAF"; has "$out" "--com2=124.200" "COM2 tuned to approach"
out="$(fgfs-mga --airport KMCN -n 2>&1)"; has "$out" "--com1=119.300" "other airports still read fgdata's apt.dat"
out="$(fgfs-mga --ramp -n 2>&1)"; has "$out" "--parkpos=New\\ Ramp\\ Start\\ 97" "--ramp starts at the default KEZM tie-down"; hasnt "$out" "--runway=" "--ramp gives no runway"
out="$(fgfs-mga --ramp=GA1 -n 2>&1)"; has "$out" "--parkpos=GA1" "--ramp=SPOT picks the spot"
out="$(fgfs-mga --ramp --runway 20 -n 2>&1)"; has "$out" "--runway=20" "--runway wins over --ramp"; hasnt "$out" "--parkpos=" "no parking with --runway"
out="$(fgfs-mga --ramp -n 2>&1)"; hasnt "$out" "will start on a runway" "--ramp: spot found, no warning"
out="$(fgfs-mga --ramp=Nope -n 2>&1)"; has "$out" "no parking spot named \"Nope\"" "--ramp: unknown spot is named"; has "$out" "Spots: GA1, New Ramp Start 97" "--ramp: lists the real spots"
out="$(fgfs-mga --ramp --launcher -n 2>&1)"; has "$out" "Location page decides" "--ramp with the launcher window: says where to pick the spot"
# 2026-12-18 board: a config that sets FG_SCENERY_DIRS itself used to leave the own data out (started on the runway).
cp "$HOME/.config/fgfs-mga/config" "$T/config.keep"; echo "FG_SCENERY_DIRS=\"$T/myscenery\"" >> "$HOME/.config/fgfs-mga/config"
out="$(fgfs-mga --ramp -n 2>&1)"; has "$out" "--fg-scenery=$MS:$T/myscenery" "own data first also when the config sets FG_SCENERY_DIRS"; hasnt "$out" "will start on a runway" "--ramp with a config scenery list: spot found"
echo "FG_SCENERY_DIRS=\"$MS:$T/myscenery\"" >> "$HOME/.config/fgfs-mga/config"
out="$(fgfs-mga -n 2>&1)"; has "$out" "--fg-scenery=$MS:$T/myscenery " "own data listed once"
echo 'MGA_SCENERY=""' >> "$HOME/.config/fgfs-mga/config"; echo "FG_SCENERY_DIRS=\"$T/myscenery\"" >> "$HOME/.config/fgfs-mga/config"
out="$(fgfs-mga -n 2>&1)"; has "$out" "--fg-scenery=$T/myscenery " "MGA_SCENERY=\"\" in the config leaves it out"
cp "$T/config.keep" "$HOME/.config/fgfs-mga/config"
rm -rf "$MS"; out="$(fgfs-mga -n 2>&1)"; hasnt "$out" "fgfs-mga-scenery" "no own airport data: scenery list as before"
out="$(fgfs-mga --ramp -n 2>&1)"; has "$out" "no KEZM ground network" "--ramp with no airport data says it will start on a runway"
hasnt "$out" "--fg-home" "no --fg-home flag"
# ---- OpenStreetMap 3D scenery (osm2city layers; FlightGear 2024.1 ships them all off) ----
out="$(fgfs-mga -n 2>&1)"; has "$out" "scenery-path-suffix\[2\]/enabled=true" "balanced: OSM buildings on"
has "$out" "scenery-path-suffix\[0\]/enabled=true" "balanced: OSM pylons on"; has "$out" "scenery-path-suffix\[1\]/enabled=true" "balanced: OSM roads on"
has "$out" "scenery-path-suffix\[4\]/enabled=true" "balanced: OSM details on"; has "$out" "scenery-path-suffix\[5\]/enabled=true" "balanced: OSM trees on"
has "$out" "osm-buildings=true" "OSM buildings flag on"; has "$out" "osm buildings,roads,pylons,details,trees" "OSM layers in the summary"
out="$(fgfs-mga fast -n 2>&1)"; has "$out" "scenery-path-suffix\[2\]/enabled=true" "fast: OSM buildings on"; has "$out" "scenery-path-suffix\[1\]/enabled=false" "fast: OSM roads off (frame rate)"
out="$(fgfs-mga high -n 2>&1)"; last="$(tr ' ' '\n' <<<"$out" | grep -E -- '--(en|dis)able-random-buildings' | tail -1)"
[[ "$last" == --disable-random-buildings ]] && ok "high: random buildings off under OSM buildings" || bad "high: random buildings still on with OSM buildings ($last)"
for pr in balanced high; do
  out="$(fgfs-mga $pr -n 2>&1)"; objs="$(tr ' ' '\n' <<<"$out" | grep -E -- '--(en|dis)able-random-objects' | sort -u | tr '\n' ' ')"
  if [[ "$objs" == "--disable-random-objects " ]]; then ok "$pr: random objects (made-up apartment blocks) off under OSM buildings"
  else bad "$pr: random objects not off once with OSM buildings ($objs)"; fi
done
out="$(fgfs-mga high -n --no-osm 2>&1)"; objs="$(tr ' ' '\n' <<<"$out" | grep -E -- '--(en|dis)able-random-objects' | tr '\n' ' ')"
[[ "$objs" == "--enable-random-objects " ]] && ok "high --no-osm: random objects stay as the preset has them" || bad "high --no-osm: random objects changed ($objs)"
out="$(fgfs-mga --no-osm -n 2>&1)"; hasnt "$out" "suffix\\[[0-4]\\]/enabled=true" "--no-osm: every OSM layer off but Trees"; has "$out" "suffix\\[5\\]/enabled=true" "--no-osm: the Trees layer stays on for the lidar trees (always on)"; hasnt "$out" ", osm " "--no-osm: no OSM in the summary"
out="$(fgfs-mga --osm buildings,roads -n 2>&1)"; has "$out" "scenery-path-suffix\[1\]/enabled=true" "--osm LIST: roads on"; has "$out" "scenery-path-suffix\[0\]/enabled=false" "--osm LIST: pylons off"
out="$(fgfs-mga --osm=bogus -n 2>&1)"; has "$out" "unknown layer(s): bogus" "--osm: unknown layer refused"
out="$(fgfs-mga --osm-download -n 2>&1)"; has "$out" "fgfs-mga-terrasync isn't installed" "--osm-download without the tool says so"
TS_TOOL="$HOME/.local/share/fgfs-mga/tools/fgfs-mga-terrasync"; mkdir -p "${TS_TOOL%/*}"; install -m 755 "$ROOT/src/fgfs-mga-terrasync" "$TS_TOOL"
out="$(fgfs-mga --osm-download --lat 32.2 --lon -83.18 -n 2>&1)"; has "$out" "fgfs-mga-terrasync 32.2 -83.18 1" "--osm-download around an in-air start, 3x3 tiles"
mkdir -p "$MS/NavData/apt"; printf '%s\n' I "1200 Version" "1    304 0 0 KEZM Heart of Georgia Regl" \
  "100 30.48 1 0 0.25 0 2 0 02 32.20500000 -83.12900000 0 0 2 0 0 0 20 32.22400000 -83.12600000 0 0 2 0 0 0" "99" > "$MS/NavData/apt/fgfs-mga-KEZM.dat"
out="$(fgfs-mga --osm-download -n 2>&1)"; has "$out" "fgfs-mga-terrasync 32.20500000 -83.12900000 1" "--osm-download around the airport (its first runway end)"
out="$(fgfs-mga --buildings -n 2>&1)"; has "$out" "fgfs-mga-buildings isn't installed" "--buildings without the tool says so"
BLD_TOOL="${TS_TOOL%/*}/fgfs-mga-buildings"; install -m 755 "$ROOT/src/fgfs-mga-buildings" "$BLD_TOOL"
out="$(fgfs-mga --buildings -n 2>&1)"; has "$out" "would first download scenery" "--buildings fetches the OSM tiles first (overlap check, ground)"
has "$out" "fgfs-mga-buildings build 32.20500000 -83.12900000 1 --km 15 --if-needed" "--buildings builds the 3x3 tiles around the airport"
has "$out" "lidar heights within 6 km" "--buildings measures lidar heights within 6 km of the start"
has "$out" "fgfs-mga-buildings models 32.20500000 -83.12900000 15 --if-needed --tex 1024" "--buildings models the MGA campus from the lidar, roof photo 1024 px on balanced"
out2="$(fgfs-mga fast --buildings -n 2>&1)"; has "$out2" "models 32.20500000 -83.12900000 15 --if-needed --tex 512" "fast: a 512 px roof photo"
has "$out" "fgfs-mga-buildings trees 32.20500000 -83.12900000 3 --if-needed" "--buildings plants the lidar's trees, 3 km on balanced"
has "$out" "scenery-path-suffix\\[5\\]/enabled=true" "real trees: FlightGear's Trees layer is drawn"
out="$(fgfs-mga high --buildings -n 2>&1)"; has "$out" "trees 32.20500000 -83.12900000 6 --if-needed" "high plants trees over the whole lidar area (6 km)"
out="$(fgfs-mga fast --buildings -n 2>&1)"; has "$out" "trees 32.20500000 -83.12900000 3 --if-needed" "fast plants 3 km too (covers the KEZM pattern)"
out="$(fgfs-mga --buildings --real-trees=10 --osm buildings -n 2>&1)"; has "$out" "trees 32.20500000 -83.12900000 10 --if-needed" "--real-trees=KM: a fast machine plants further"
has "$out" "scenery-path-suffix\\[5\\]/enabled=true" "--osm without trees still draws the Trees layer for the lidar trees"
out="$(fgfs-mga --buildings --no-real-trees -n 2>&1)"; has "$out" "plant the lidar's trees" "--no-real-trees: the trees stay on (always on, Jan 1 2027)"; has "$out" "the lidar trees stay on" "--no-real-trees says the trees stay on"
out="$(fgfs-mga --buildings -n 2>&1)"; has "$out" "vegetation-density=0" "lidar trees: random vegetation on at density 0, since FlightGear's tree effect draws nothing with it off (board, Dec 24)"
has "$out" "enable-random-vegetation" "lidar trees: --enable-random-vegetation passed"
grep -qF -- "--disable-random-vegetation" <<<"$out" && bad "lidar trees: balanced still passes --disable-random-vegetation (fgfs keeps the first)" || ok "lidar trees: only one random-vegetation option"
out="$(fgfs-mga high --buildings -n 2>&1)"; grep -qF "vegetation-density=0" <<<"$out" && bad "high: random trees turned to density 0" || ok "high keeps FlightGear's random trees as well"
for p in fast balanced training; do out="$(fgfs-mga $p -n 2>&1)"; has "$out" "vegetation-density=0" "$p: lidar trees drawn with no --buildings (random vegetation on at density 0)"; has "$out" "lidar trees: planted earlier and kept" "$p: trees already planted are kept without fetching tiles"; done
out="$(fgfs-mga --no-trees -n 2>&1)"; has "$out" "vegetation-density=0" "--no-trees turns off only FlightGear's made-up trees; the lidar trees stay drawn"
out="$(fgfs-mga raw -n 2>&1)"; grep -qF "vegetation-density=0" <<<"$out" && bad "raw changed vegetation" || ok "raw adds nothing, trees included"
mv "$HOME/.cache/fgfs-mga/buildings/lidar-trees.csv" "$T/trees.csv"; out="$(fgfs-mga -n 2>&1)"; has "$out" "would plant the lidar's trees" "first launch with no trees yet plants them"; has "$out" "would first download scenery" "first launch fetches the tiles the trees need"; mv "$T/trees.csv" "$HOME/.cache/fgfs-mga/buildings/lidar-trees.csv"
mkdir -p "$HOME/.fgfs/fgfs-mga-scenery/Objects"; echo '{"stamp": "models depth 8 x v-1 code 1 photo none", "sites": []}' > "$HOME/.fgfs/fgfs-mga-scenery/Objects/fgfs-mga-models.json"
out="$(fgfs-mga -n 2>&1)"; has "$out" "would take away site models made by an older version" "every launch checks for a campus model made by an older version (board, Dec 24)"
OVL="$HOME/.local/share/fgfs-mga/airports"; mkdir -p "$OVL/source"; cp "$ROOT/../world/airports/pavement_overlay.py" "$ROOT/../world/airports/earcut.py" "$OVL/"; cp "$ROOT/../world/airports/source/KEZM.apt.dat" "$OVL/source/"
out="$(fgfs-mga -n 2>&1)"; has "$out" "would draw KEZM's real taxiways and ramps" "every launch draws KEZM's real taxiways and ramps from the airport file (made once, remade when it changes)"
rm -f "$HOME/.fgfs/fgfs-mga-scenery/Objects/fgfs-mga-models.json"
hk="$HOME/.config/fgfs-mga/launch.d"; mkdir -p "$hk"; printf 'ARGS+=("--prop:/sim/test/launch-hook=1"); say "test hook ran"\n' > "$hk/10-test.sh"
out="$(fgfs-mga -n 2>&1)"; has "$out" "launch-hook=1" "a launch hook in ~/.config/fgfs-mga/launch.d can add options"
out="$(fgfs-mga --no-launch-hooks -n 2>&1)"; grep -qF "launch-hook=1" <<<"$out" && bad "--no-launch-hooks still ran the hook" || ok "--no-launch-hooks skips the hooks"
printf 'false\n' > "$hk/20-broken.sh"; out="$(fgfs-mga -n 2>&1)"; has "$out" "launch hook 20-broken.sh failed" "a failing launch hook is reported and the launch goes on"
rm -rf "$hk"
grep -Eq '^ADDONS="[^"]* mga-airstart( |")' "$ROOT/src/fgfs-mga" \
  && grep -Eq '^ADDONS="[^"]* mga-menu( |")' "$ROOT/src/fgfs-mga" \
  && ok "default add-ons include mga-airstart and mga-menu (in-air starts begin with the engine running; board, Dec 24)" \
  || bad "mga-airstart or mga-menu not in the default add-ons"
grep -q 'mga-airstart' "$ROOT/../install.sh" && ok "install.sh installs mga-airstart" || bad "install.sh leaves mga-airstart out"
out="$(fgfs-mga --real-trees=99 -n 2>&1)"; has "$out" "KM is 0.2 to 15" "--real-trees=KM out of range is refused"
out="$(fgfs-mga --real-trees -n 2>&1)"; has "$out" "would first download scenery" "--real-trees alone fetches the tiles it needs first"
# Fences reach the wildlife add-on: FlightGear lets Nasal read only its own folders and --allow-nasal-read ones,
# by real path, so the launcher hands over the cache's real path (the board's FlightGear refused a linked one).
FEN_TOOL="$HOME/.local/share/fgfs-mga/tools/fgfs-mga-fences"; mkdir -p "${FEN_TOOL%/*}" "$T/fence-real"
ln -sfn "$T/fence-real" "$T/fence-link"
cat > "$FEN_TOOL" <<'PYEOF'
import os
c = os.environ["FGFS_MGA_FENCES_CACHE"]
os.makedirs(c, exist_ok=True)
open(os.path.join(c, "fences.txt"), "w").write("F fence 3.00 1 1 x 32.2 -83.1 32.21 -83.1\n")
open(os.path.join(c, "source.txt"), "w").write("live test\n")
PYEOF
chmod +x "$FEN_TOOL"
out="$(FGFS_MGA_FENCES_CACHE="$T/fence-link" fgfs-mga --airport KEZM --addons mga-wildlife 2>&1)"
has "$out" "ARG --allow-nasal-read=$T/fence-real" "fences: FlightGear may read the fence cache (its real path)"
has "$out" "ARG --prop:/sim/mga-wildlife/fence-file=$T/fence-real/fences.txt" "fences: the add-on gets the real path, not the link"
rm -f "$FEN_TOOL"

# a refused building download must not stop the flight (board, Dec 23: the old Georgia link answered 409 forever)
# a local server that answers 404 to everything; it writes its port to a file once it listens
python3 -c 'import http.server,sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self): self.send_error(404)
    def log_message(self,*a): pass
s=http.server.HTTPServer(("127.0.0.1",0),H); open(sys.argv[1]+".tmp","w").write(str(s.server_port))
import os; os.replace(sys.argv[1]+".tmp",sys.argv[1]); s.serve_forever()' "$T/srv.port" & SRV=$!
PORT=""; for _ in $(seq 100); do [[ -s "$T/srv.port" ]] && PORT="$(cat "$T/srv.port")" && break; sleep 0.1; done
[[ -n "$PORT" ]] || bad "stub server for the refused-download check did not start"
cp "$HOME/.config/fgfs-mga/config" "$T/config.osm"; echo "OSM_RING=0" >> "$HOME/.config/fgfs-mga/config"
out="$(FGFS_MGA_TS_WS20="http://127.0.0.1:$PORT/" FGFS_MGA_TS_O2C="http://127.0.0.1:$PORT/" FGFS_MGA_FOOTPRINTS_INDEX="http://127.0.0.1:$PORT/dataset-links.csv" \
  FGFS_MGA_DOF_URL="http://127.0.0.1:$PORT/DOF.ZIP" timeout 60 fgfs-mga --buildings 2>&1)"
has "$out" "flying with the OpenStreetMap buildings only" "--buildings: a refused download says so"; has "$out" "FGFS(" "--buildings: FlightGear still starts after a refused download"
hasnt "$out" "trying again" "--buildings: a refused download is not retried"
cp "$T/config.osm" "$HOME/.config/fgfs-mga/config"; kill "$SRV" 2>/dev/null; wait "$SRV" 2>/dev/null
rm -rf "$MS" "$TS_TOOL" "$BLD_TOOL"
if o="$(python3 -I "$ROOT/tests/test_terrasync_ring.py" 2>&1)"; then ok "ring download of the 9 tiles around KEZM (tests/test_terrasync_ring.py)"; else bad "ring download: run python3 tests/test_terrasync_ring.py"; tail -15 <<<"$o"; fi
if o="$(python3 -I "$ROOT/tests/test_buildings.py" 2>&1)"; then ok "building footprints, overlap and public-record heights (tests/test_buildings.py)"; else bad "buildings: run python3 tests/test_buildings.py"; tail -15 <<<"$o"; fi
if o="$(python3 -I "$ROOT/tests/test_fences.py" 2>&1)"; then ok "fence ground where fgelev finds none: $(grep -c '^PASS' <<<"$o") checks (tests/test_fences.py)"; else bad "fences: run python3 tests/test_fences.py"; tail -15 <<<"$o"; fi
if o="$(python3 -I "$ROOT/tests/test_lidar.py" 2>&1)"; then ok "lidar heights: $(grep -c '^PASS' <<<"$o") checks$(grep -q '^SKIP' <<<"$o" && echo ', skipped: no lidar reader here (CI installs one)') (tests/test_lidar.py)"; else bad "lidar: run python3 tests/test_lidar.py"; tail -15 <<<"$o"; fi
out="$(fgfs-mga fast seminole --runway 20 --fps --prop:/foo=1 -n 2>&1)"
has "$out" "--aircraft=SenecaII" "fleet name"; has "$out" "--fog-fastest" "preset fast"; has "$out" "--prop:/foo=1" "pass-through flag"
# fleet round 4: graphics flags, Cabri G2, MGA livery on the stand-ins
out="$(fgfs-mga balanced -n 2>&1)"; has "$out" "--prop:/sim/rendering/multi-samples=4" "balanced has 4x anti-aliasing"; has "$out" "--prop:/sim/rendering/shadows/enabled=false" "balanced keeps shadows off"
out="$(fgfs-mga fast -n 2>&1)"; hasnt "$out" "multi-samples=4" "fast has no anti-aliasing"
out="$(fgfs-mga high -n 2>&1)"; has "$out" "--prop:/sim/rendering/shadows/enabled=true" "high has shadows"; has "$out" "--enable-random-vegetation" "high has trees"
out="$(fgfs-mga balanced --aa 0 --shadows --trees -n 2>&1)"
has "$out" "--prop:/sim/rendering/multi-samples=0" "--aa 0 turns anti-aliasing off"; has "$out" "--prop:/sim/rendering/shadows/enabled=true" "--shadows"; has "$out" "--enable-random-vegetation" "--trees"
out="$(fgfs-mga high --aa 8 --no-shadows --no-trees -n 2>&1)"
has "$out" "--prop:/sim/rendering/multi-samples=8" "--aa 8"; [[ "$(grep -n -- 'shadows/enabled=false' <<<"$out" | tail -1 | cut -d: -f1)" -gt "$(grep -n -- 'shadows/enabled=true' <<<"$out" | tail -1 | cut -d: -f1)" ]] && ok "--no-shadows comes after the preset" || bad "--no-shadows order"
out="$(fgfs-mga --aa 3 -n 2>&1)"; has "$out" "--aa takes 0, 2, 4 or 8" "--aa rejects 3"
out="$(fgfs-mga cabri -n 2>&1)"; has "$out" "--aircraft=R22" "cabri falls back to the R22 when the Cabri G2 isn't installed"
touch "$A/R22/Cabri-G2-set.xml"; out="$(fgfs-mga cabri -n 2>&1)"; has "$out" "--aircraft=Cabri-G2" "cabri picks the Cabri G2"
out="$(fgfs-mga r22 -n 2>&1)"; has "$out" "--aircraft=R22" "r22 stays the R22"; rm -f "$A/R22/Cabri-G2-set.xml"
mkdir -p "$A/R22/Models/Liveries"; touch "$A/R22/Models/Liveries/MGA-N0MGA.xml"
out="$(fgfs-mga r22 -n 2>&1)"; has "$out" "--prop:/sim/model/livery/name=MGA\\ Aviation\\ N0MGA" "MGA livery picked when installed"
out="$(fgfs-mga r22 -n -- --prop:/sim/model/livery/name=Red 2>&1)"; hasnt "$out" "livery/name=MGA\\ Aviation" "own livery wins"; has "$out" "livery/name=Red" "own livery passed"
rm -rf "$A/R22/Models"
out="$(fgfs-mga-training-aeonwave performance -n 2>&1)"
has "$out" "flightgear-2024.1.7/build-aeonwave/src/Main/fgfs" "aeonwave picks the 2024.1.7 build first"
has "$out" "flightgear-aeonwave-prefix/lib" "aeonwave library path"; has "$out" "LD_LIBRARY_PATH=$HOME/builds/aeonwave-fixed-prefix/lib/aarch64-linux-gnu" "aeonwave uses the NEON-fixed library first"; hasnt "$out" "AAX_NO_SIMD_SUPPORT" "aeonwave keeps NEON on"; has "$out" "--sound-device=PulseAudio" "aeonwave sound device"; has "$out" "PIPEWIRE_LATENCY=1024" "aeonwave latency"; has "$out" "PULSE_PROP=node.force-quantum=1024" "stream quantum 1024"; has "$out" "preset performance" "old preset name performance"
# ---- sound routing: a virtual-surround default sink is skipped for the output it feeds ----
cat > "$B/pactl" <<'PEOF'
#!/bin/bash
case "$*" in
  get-default-sink) echo "${FAKE_DEFAULT:-effect_input.virtual-surround-kemar}" ;;
  "list sink-inputs") printf 'Sink Input #35\n\tDriver: PipeWire\n\tSink: 68\n\tProperties:\n\t\tnode.name = "effect_output.virtual-surround-kemar"\n' ;;
  "list short sinks") printf '34\teffect_input.virtual-surround-kemar\tPipeWire\n68\talsa_output.platform-hdmi1-sound.pro-output-0\tPipeWire\n' ;;
esac
PEOF
chmod +x "$B/pactl"
out="$(fgfs-mga --aeonwave -n 2>&1)"; has "$out" "PULSE_SINK=alsa_output.platform-hdmi1-sound.pro-output-0" "virtual surround skipped for its real output"
has "$out" "sound to alsa_output.platform-hdmi1" "sound output named in the summary"
out="$(FAKE_DEFAULT=alsa_output.usb-dac fgfs-mga -n 2>&1)"; hasnt "$out" "PULSE_SINK=" "plain default sink left alone"
# ---- sound test: the chime goes to the output a flight uses, and says what it played on ----
cat > "$B/pactl" <<'PEOF'
#!/bin/bash
case "$*" in
  get-default-sink) echo "${FAKE_DEFAULT:-effect_input.virtual-surround-kemar}" ;;
  "list sink-inputs") printf 'Sink Input #35\n\tDriver: PipeWire\n\tSink: 68\n\tProperties:\n\t\tnode.name = "effect_output.virtual-surround-kemar"\n' ;;
  "list short sinks") printf '34\teffect_input.virtual-surround-kemar\tPipeWire\n68\talsa_output.platform-hdmi1-sound.pro-output-0\tPipeWire\n' ;;
  "list sinks") printf 'Sink #34\n\tState: SUSPENDED\n\tName: effect_input.virtual-surround-kemar\n\tDescription: Virtual Surround Sink\n\tMute: no\n\tVolume: front-left: 65536 / 100%% / 0.00 dB\nSink #68\n\tState: SUSPENDED\n\tName: alsa_output.platform-hdmi1-sound.pro-output-0\n\tDescription: HDMI 1 Output\n\tMute: %s\n\tVolume: front-left: 26214 /  %s%% / -12.04 dB\n' "${FAKE_MUTE:-no}" "${FAKE_VOL:-40}" ;;
esac
PEOF
chmod +x "$B/pactl"
printf '#!/bin/bash\necho "PWPLAY $*"; f="${*: -1}"; [[ -s "$f" ]] && echo "WAVBYTES $(stat -c %%s "$f")"\n' > "$B/pw-play"; chmod +x "$B/pw-play"
before="$(snap)"; out="$(fgfs-mga sound-test -n 2>&1)"
has "$out" "would play the test chime with pw-play on alsa_output.platform-hdmi1-sound.pro-output-0" "sound-test dry run names player and output"
[[ "$before" == "$(snap)" ]] && ok "sound-test dry run writes nothing" || bad "sound-test dry run wrote files"
out="$(fgfs-mga sound-test 2>&1)"
has "$out" "PWPLAY --target=alsa_output.platform-hdmi1-sound.pro-output-0" "chime skips virtual surround, like a flight"
has "$out" "WAVBYTES 288044" "chime is 1.5 s of 48 kHz stereo"
has "$out" "on HDMI 1 Output." "sound-test names the output"; hasnt "$out" "muted" "unmuted output not called muted"
out="$(FAKE_MUTE=yes FAKE_VOL=5 fgfs-mga sound-test 2>&1)"
has "$out" "That output is muted" "sound-test warns about a muted output"; has "$out" "volume is at 5%" "sound-test warns about a low volume"
out="$(FAKE_DEFAULT=alsa_output.usb-dac fgfs-mga test-sound 2>&1)"; has "$out" "PWPLAY --target=alsa_output.usb-dac" "plain default sink used as is"
out="$(fgfs-mga sound-test --loud 2>&1)"; has "$out" "takes no options" "sound-test refuses unknown options"
rm -f "$B/pw-play"
out="$(fgfs-mga --help 2>&1)"; has "$out" "Settings live in ~/.config/fgfs-mga/config" "help shows the whole comment block"; has "$out" "fgfs-mga sound-test" "help lists sound-test"

# ---- Panel Trainer on its own (fgfs-mga trainer) ----
PS="$T/ps-mock"; mkdir -p "$PS"
printf 'import argparse\np=argparse.ArgumentParser(); p.add_argument("--page")\n' >"$PS/main.py"
printf '#!/usr/bin/env bash\necho "PS-RUN $*"\n' >"$PS/run.sh"
out="$(PANEL_STUDIO="$PS" fgfs-mga trainer 2>&1)"; has "$out" ".venv is missing" "trainer says how to make Panel Studio's .venv"; has "$out" "./install.sh" "trainer names install.sh"
[[ ! -e "$PS/.venv" ]] && ok "trainer installs nothing" || bad "trainer made a .venv"
mkdir -p "$PS/.venv/bin"; printf '#!/bin/sh\n' >"$PS/.venv/bin/python"; chmod +x "$PS/.venv/bin/python"
before="$(snap)"; out="$(PANEL_STUDIO="$PS" fgfs-mga trainer -n 2>&1)"
has "$out" "would open Panel Trainer (trainer) with $PS/run.sh --page trainer" "trainer dry run names the page"
[[ "$before" == "$(snap)" ]] && ok "trainer dry run writes nothing" || bad "trainer dry run wrote files"
out="$(PANEL_STUDIO="$PS" fgfs-mga trainer 2>&1)"; has "$out" "PS-RUN --page trainer" "trainer starts Panel Studio on the Panel Trainer page"
out="$(PANEL_STUDIO="$PS" fgfs-mga trainer garmin 2>&1)"; has "$out" "PS-RUN --page garmin" "trainer garmin opens the avionics trainer"
out="$(PANEL_STUDIO="$PS" fgfs-mga trainer --fly 2>&1)"; has "$out" "trainer takes garmin" "trainer refuses unknown options"
OLD="$T/ps-old"; mkdir -p "$OLD"; echo 'print(1)' >"$OLD/main.py"; cp "$PS/run.sh" "$OLD/"
out="$(PANEL_STUDIO="$OLD" fgfs-mga trainer -n 2>&1)"; has "$out" "not found" "trainer skips a Panel Studio without --page"
out="$(fgfs-mga --help 2>&1)"; has "$out" "fgfs-mga trainer [garmin]" "help lists trainer"
rm -f "$B/pactl"
out="$(fgfs-mga -n 2>&1)"; has "$out" "--disable-developer" "developer alerts off by default"
out="$(fgfs-mga r44 --build system --telemetry --weather-in -n 2>&1)"
has "$out" "$T/sys/fgfs" "system build"; has "$out" "--aircraft=raven" "r44"
has "$out" "fg_telemetry_out" "telemetry socket"; has "$out" "fg_weather_in.xml isn't in" "missing protocol warned"
out="$(fgfs-mga-fleet c337 balanced -n 2>&1)"; has "$out" "--aircraft=Cessna337" "old fleet name"
out="$(fg-rock5b visual 2>&1)"; has "$out" "TOOL fg-rock5b visual" "fg-rock5b still runs original via gui"
out="$(fgfs-mga update build 2>&1)"; has "$out" "TOOL fgfs-mga-update build" "fgfs-mga update"
out="$(fgfs-mga-controller-setup 2>&1)"; has "$out" "TOOL fgfs-mga-controller-setup" "controller shim"
out="$(fgfs-mga warrior quality --no-addons 2>&1)"; has "$out" "ARG --aircraft=PA28-161-160" "real run execs fgfs"; hasnt "$out" "--addon=" "--no-addons"
out="$(fgfs-mga pa18 --no-addons 2>&1)"; has "$out" "ARG --aircraft-dir=$CAT/Aircraft/J3Cub" "pa18 found in the package catalog folder"
touch "$A/PA28/PA28R-201-set.xml"
out="$(fgfs-mga arrow --engen -n 2>&1)"; has "$out" "install-engen-arrow.sh" "--engen says how to add EnGen when it is missing"
touch "$A/PA28/PA28R-201-engen-sound.xml"
out="$(fgfs-mga arrow --engen --no-addons 2>&1)"; has "$out" "ARG --prop:/sim/sound/path=Aircraft/PA28/PA28R-201-engen-sound.xml" "--engen flies the Arrow with the EnGen sound file"
out="$(fgfs-mga arrow --no-addons 2>&1)"; hasnt "$out" "engen-sound" "the Arrow without --engen keeps its own sound"
rm -f "$A/PA28/PA28R-201-set.xml" "$A/PA28/PA28R-201-engen-sound.xml"
out="$(fgfs-mga list 2>&1)"; has "$out" "fgfs-mga update" "list shows tools"; has "$out" "fgfs-mga controls" "controls tool listed"
python3 -m py_compile "$HOME/.local/share/fgfs-mga/tools/fgfs-mga-controls" && ok "controls tool installed" || bad "controls tool"
grep -q 'Exec=.*fgfs-mga --launcher' "$AP/fgfs-mga.desktop" && ok "menu entry opens the launcher window" || bad "menu entry Exec";
grep -q '^Exec=.*fgfs-mga controls gui$' "$AP/fgfs-mga.desktop" && grep -q '^Actions=controls;' "$AP/fgfs-mga.desktop" && ok "menu entry has a Controls action" || bad "Controls action"
grep -q '^Exec=.*fgfs-mga career$' "$AP/fgfs-mga.desktop" && grep -q '^Actions=.*career;' "$AP/fgfs-mga.desktop" && ok "menu entry has a Career action" || bad "Career action"
o2="$(env -u DISPLAY fgfs-mga warrior 2>&1)"; has "$o2" "Controls check:" "start warns when the sticks aren't set up"; has "$o2" "FGFS(" "and still starts FlightGear"
# Red Griffin ATC's aircraft type follows the fleet plane flown (board Dec 23: the Warrior showed "Small multi engine")
mkdir -p "$HOME/.fgfs/Export"
printf '<?xml version="1.0"?>\n<PropertyList>\n  <callsign type="string">N0MGA</callsign>\n  <aircraft-type type="string">Small multi engine</aircraft-type>\n</PropertyList>\n' > "$HOME/.fgfs/Export/RedGriffinATC-config.xml"
rg="$(env -u DISPLAY fgfs-mga warrior 2>&1)"
has "$rg" "Red Griffin ATC aircraft type: Small single engine" "Red Griffin: the Warrior is set to small single engine"
grep -q '<aircraft-type type="string">Small single engine</aircraft-type>' "$HOME/.fgfs/Export/RedGriffinATC-config.xml" && grep -q 'N0MGA' "$HOME/.fgfs/Export/RedGriffinATC-config.xml" \
  && ok "Red Griffin: its config file keeps its other settings" || bad "Red Griffin config: $(cat "$HOME/.fgfs/Export/RedGriffinATC-config.xml")"
rg="$(env -u DISPLAY fgfs-mga seneca 2>&1)"; has "$rg" "Red Griffin ATC aircraft type: Small multi engine" "Red Griffin: the Seneca is set to small multi engine"
rg="$(env -u DISPLAY fgfs-mga warrior --no-addons 2>&1)"; hasnt "$rg" "Red Griffin ATC aircraft type" "Red Griffin: left alone without add-ons"
twins="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(" ".join(sorted(f for a in d["aircraft"] if a.get("engines",1)>=2 for f in a["fleet"])))' "$ROOT/fleet-specs/fleet-specs.json")"
[[ "$twins" == "c337 seminole seminole-nxi seneca" ]] && ok "Red Griffin: the launcher's twins match the fleet specs" || bad "fleet specs twins are: $twins"
# Dec 26: a backup copy beside an aircraft (fgfs-mga board's old folder.bak-YYYYMMDD) must never load in its place
for d in bakpick.bak-20261225 bakpick; do mkdir -p "$HOME/.fgfs/Aircraft/$d"; printf '<?xml version="1.0"?>\n<PropertyList><sim><description>bak test</description></sim></PropertyList>\n' > "$HOME/.fgfs/Aircraft/$d/bakpick-set.xml"; done
ob="$(fgfs-mga -n bakpick 2>&1)"; has "$ob" "Aircraft/bakpick" "an aircraft id picks its own folder"; hasnt "$ob" "bakpick.bak-" "and never a backup copy beside it"
rm -rf "$HOME/.fgfs/Aircraft/bakpick"; ob="$(fgfs-mga -n bakpick 2>&1)"; hasnt "$ob" "aircraft-dir=$HOME/.fgfs/Aircraft/bakpick.bak-" "a backup copy alone is not used"
rm -rf "$HOME/.fgfs/Aircraft/bakpick.bak-20261225"
o2="$(fgfs-mga -n warrior 2>&1)"; [[ "$o2" != *"Controls check"* ]] && ok "dry run skips the controls check" || bad "dry run ran the check"
o3="$(fgfs-mga -n 2>&1)"; hasnt "$o3" "fgfs-mga-ffb" "no force feedback when the Evo has no FF driver (FFB=auto)"
mkdir -p "$T/fakedev"; ln -sf "$T/fakedev/event999" "$T/fakedev/evo"; : > "$T/fakedev/event999"
o3="$(FGFS_MGA_FFB_NODE="$T/fakedev/evo" fgfs-mga -n 2>&1)"; has "$o3" "force feedback is off: the Evo Force's driver isn't loaded" "plugged-in Evo with no FF driver: launch says why force feedback is off"
hasnt "$o3" "fgfs-mga-ffb" "and doesn't start the bridge"
o3="$(fgfs-mga --ffb -n 2>&1)"; has "$o3" "5630\,udp\,fgfs-mga-ffb" "--ffb sends FlightGear's data to the bridge"; has "$o3" "force feedback" "summary says force feedback is on"
[[ -x "$HOME/.local/share/fgfs-mga/tools/fgfs-mga-ffb" && -f "$HOME/.local/share/fgfs-mga/tools/fgfs-mga-ffb.xml" ]] && ok "force feedback bridge installed" || bad "ffb tool install"
o3="$(fgfs-mga ffb show 2>&1)"; has "$o3" "master" "fgfs-mga ffb show prints the settings"
python3 "$ROOT/tests/ffb_test.py" >/dev/null 2>&1 && ok "force feedback bridge (tests/ffb_test.py)" || bad "ffb bridge: run python3 tests/ffb_test.py"
python3 "$ROOT/../aircraft/cosmic-ufo-east-beach/tests/test_wub_wub.py" >/dev/null 2>&1 && ok "Cosmic UFO wub-wub easter egg (aircraft/cosmic-ufo-east-beach/tests/test_wub_wub.py)" || bad "wub-wub: run python3 aircraft/cosmic-ufo-east-beach/tests/test_wub_wub.py"
 has "$out" "aeonwave  yes" "list shows builds"
out="$(fgfs-mga legacy aeonwave x 2>&1)"; has "$out" "ORIGINAL AEONWAVE x" "legacy aeonwave"
out="$(fgfs-mga legacy 2>&1)"; has "$out" "ORIGINAL TRAINING" "legacy training"

# ---- re-run, tidy, undo ----
sed -i '/^Actions=/d; /^\[Desktop Action controls\]/,$d' "$AP/fgfs-mga.desktop"   # an entry from before Controls existed
out="$(bash install-fgfs-mga.sh 2>&1)"; has "$out" "Already a shim: fgfs-mga-training" "re-run safe"; has "$out" "Kept your existing config" "config kept"
has "$out" "added a 'Controls (sticks, sensitivity, curves)' action" "re-run adds Controls to an older menu entry"
has "$out" "added a 'Board update and 2-minute checks' action" "re-run adds Board to an older menu entry"
has "$out" "added a 'Career (missions in order)' action" "re-run adds Career to an older menu entry"
grep -q '^Exec=.*fgfs-mga --launcher$' "$AP/fgfs-mga.desktop" && grep -q '^Actions=controls;' "$AP/fgfs-mga.desktop" && [[ $(grep -c 'Desktop Action controls' "$AP/fgfs-mga.desktop") == 1 && $(grep -c 'Desktop Action board' "$AP/fgfs-mga.desktop") == 1 && $(grep -c 'Desktop Action career' "$AP/fgfs-mga.desktop") == 1 ]] && grep -q '^Actions=controls;board;career;$' "$AP/fgfs-mga.desktop" && ok "older entry keeps --launcher, gets one action" || bad "older entry upgrade"

out="$(bash install-fgfs-mga.sh --tidy 2>&1)"
has "$out" "now runs: fgfs-mga openal" "tidy points .desktop at fgfs-mga"
grep -q "^Exec=$B/fgfs-mga update build$" "$AP/flightgear-mga-source-updater.desktop" && ok "desktop Exec keeps its argument" || bad "desktop Exec"
has "$out" "kept fgfs-mga-training (still called by: fgfs-mga-joystick-test)" "tidy keeps names still in use"
has "$out" "removed old name fg-rock5b" "tidy removes unused names"
[[ ! -e "$B/fgfs-mga-training.bak" && -e "$B/fgfs-mga-training" ]] && ok "tidy moved .bak files" || bad "tidy bak"
out="$(fgfs-mga gui low 2>&1)"; has "$out" "TOOL fg-rock5b low" "gui works after tidy"
out="$(fgfs-mga-update 2>&1)"; has "$out" "not found" "old name gone after tidy"
out="$(bash install-fgfs-mga.sh --undo 2>&1)"
has "$out" "restored $B/fg-rock5b" "undo tidy restores shims"
[[ -e "$B/fgfs-mga-training.bak" ]] && grep -q "^Exec=$B/fgfs-mga-update build" "$AP/flightgear-mga-source-updater.desktop" && [[ -x "$B/fgfs-mga" ]] && ok "undo tidy: .bak + desktop back, fgfs-mga stays" || bad "undo tidy"
out="$(bash install-fgfs-mga.sh --undo 2>&1)"      # each run is one undo step: this one is the re-run
has "$out" "restored $AP/fgfs-mga.desktop" "undo the re-run puts the older menu entry back"
out="$(bash install-fgfs-mga.sh --undo 2>&1)"
grep -q 'ORIGINAL TRAINING' "$B/fgfs-mga-training" && grep -q 'TOOL fg-rock5b' "$B/fg-rock5b" && ok "second undo restores originals" || bad "second undo"
[[ ! -e "$B/fgfs-mga" ]] && ok "fgfs-mga removed by full undo" || bad "full undo removal"

# ---- Downloads archive ----
out="$(sed 's/^DRY=0 bash/DRY=1 bash/' archive-downloads.sh | bash 2>&1)"; has "$out" "would move: $DL/fg_aircraft_sweeper.py" "archive dry run"
out="$(bash archive-downloads.sh 2>&1)"
has "$out" "moved: fgfs-mga-training" "archive moves stale copy"
[[ -f "$DL/patch_launcher_live_weather.py" && -f "$DL/fg_weather_in.xml" && ! -e "$DL/fg_aircraft_sweeper.py" ]] && ok "archive keeps patches and protocol files" || bad "archive selection"

python3 "$ROOT/tests/controls_test.py" >/dev/null 2>&1 && ok "controls wizard walk-through (tests/controls_test.py)" || bad "controls wizard walk-through: run python3 tests/controls_test.py"

# The Qt window test is optional on minimal systems; CI installs PyQt5 and runs it.
if python3 -c 'import PySide6' >/dev/null 2>&1 || python3 -c 'import PyQt5' >/dev/null 2>&1 || python3 -c 'import PySide2' >/dev/null 2>&1; then
  QT_QPA_PLATFORM=offscreen python3 "$ROOT/tests/qt_test.py" >/dev/null 2>&1 && ok "Qt controls window (tests/qt_test.py)" || bad "Qt controls window: run QT_QPA_PLATFORM=offscreen python3 tests/qt_test.py"
else
  echo "SKIP  Qt controls window (install PyQt5, PySide6 or PySide2)"
fi

echo; echo "$N checks"; (( FAIL )) && { echo "SOME TESTS FAILED"; exit 1; } || echo "ALL TESTS PASSED"
