#!/usr/bin/env bash
# Cloud bench test of the Warrior cockpit items (fgfs-mga, GPL-2.0-or-later).
#   bash bench-warrior-cockpit.sh [ground|frost|dart|shot|panel|glow]
# Needs a bench from tests/bench/setup-fg-bench.sh (BENCH, default ~/fgbench; FG_TAG 2024.1.8 for the board's
# build). Installs this package into the bench's PA28 (backups in BENCH/backups), runs the probe add-on
# through the real fgfs-mga launcher, prints its PASS/FAIL lines. Exit 0 only with no FAIL.
#   ground: ramp state, chocks and models, wheel hold at 75% power, yoke belt, stall vane, annunciator test,
#           engine-off rule for chocks, rolling free, brake check, door latch, breakers
#   frost:  a calm, clear -3 C dawn (METAR given, no real weather): frost on the glass, then heat and defroster
#   dart:   in the air over the runway, engine running, nose pushed into the ground: the gear breaks, the plane
#           stays down, the engine stops, Repair Aircraft puts the legs back
#   shot:   DRAW=1 screenshots of the cockpit and of the chocks and ropes, in BENCH/home/.fgfs/Export/bench
#   panel:  noon, pilot's seat, panel lights off: screenshots of the panel (panel_light.py measures them);
#           PANEL_TEXTURE=wood|white|leather picks the A/C Config panel finish; TIMEOFDAY=midnight CABIN_LIGHTS=1
#           [ELWIRE_COLOR=aqua] looks at the red map light and the EL-wire pinstripe at night
#   glow:   midnight, outside view, nav lights, strobes and underglow on (ELWIRE_COLOR=nav|red|aqua...)
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"; MODE="${1:-ground}"; TAG="${FG_TAG:-2024.1.8}"
BH="$BENCH/home"; OUT="$BH/.fgfs/Export/bench"; mkdir -p "$OUT"
python3 -I "$HERE/../patch_warrior.py" install "$BH/.fgfs/Aircraft/PA28" --backups "$BENCH/backups" || exit 2
extra=(); draw=(--prop:/sim/rendering/draw-mask/terrain=false --prop:/sim/rendering/draw-mask/models=false
               --prop:/sim/rendering/draw-mask/clouds=false --prop:/sim/rendering/draw-mask/aircraft=false)
case "$MODE" in
  ground) extra=(--timeofday=noon) ;;
  frost)  extra=(--timeofday=dawn "--metar=PHNL 010000Z 00000KT 9999 SKC M03/M04 A3010") ;;
  dart)   extra=(--timeofday=noon --in-air --altitude=250 --vc=90 --heading=80) ;;
  shot)   extra=(--timeofday=noon --prop:/systems/acconfig/options/welcome-skip=1 --prop:/systems/acconfig/options/no-rendering-warn=1 --prop:/sim/menubar/visibility=false); draw=(); export GALLIUM_OVERRIDE_CPU_CAPS=sse4.1 ;;
  panel)  extra=("--timeofday=${TIMEOFDAY:-noon}" "--prop:/sim/wc-probe/cabin-lights=${CABIN_LIGHTS:-0}" "--prop:/sim/wc-probe/elwire-color=${ELWIRE_COLOR:-red}" "--prop:/sim/wc-probe/view-heading=${VIEW_HEADING:-0}" --prop:/systems/acconfig/options/welcome-skip=1 --prop:/systems/acconfig/options/no-rendering-warn=1 --prop:/sim/menubar/visibility=false); draw=(); export GALLIUM_OVERRIDE_CPU_CAPS=sse4.1 ;;
  glow)   extra=(--timeofday=midnight "--prop:/sim/wc-probe/elwire-color=${ELWIRE_COLOR:-nav}" --prop:/systems/acconfig/options/welcome-skip=1 --prop:/systems/acconfig/options/no-rendering-warn=1 --prop:/sim/menubar/visibility=false); draw=(); export GALLIUM_OVERRIDE_CPU_CAPS=sse4.1 ;;
  *) echo "mode: ground, frost, dart, shot, panel or glow" >&2; exit 64 ;;
esac
HOME="$BH" timeout "${TIMEOUT:-600}" dbus-run-session -- xvfb-run -a -s "-screen 0 1024x768x24" \
  bash "$REPO/launcher/src/fgfs-mga" warrior fast --airport PHNL --runway 08L --addons "$HERE/warrior-cockpit-probe $REPO/launcher/addons/mga-checklist" -- \
  --disable-sound --wind=0@0 --disable-real-weather-fetch --geometry=800x600 --log-level=info \
  "--prop:/sim/wc-probe/mode=$MODE" "--prop:/sim/wc-probe/panel-texture=${PANEL_TEXTURE:-}" "${extra[@]}" "${draw[@]}" > "$OUT/wc-$MODE.launcher.txt" 2>&1
cp "$BH/.fgfs/fgfs.log" "$OUT/wc-$MODE.fgfs.log" 2>/dev/null
grep -E "warrior-cockpit-probe:|mgaCockpit|mga-cockpit.nas|Nasal (runtime|parse) error" "$OUT/wc-$MODE.fgfs.log" | sed 's/.*warrior-cockpit-probe: /  /' | head -60
# the checklist add-on drops a tie whose property is missing 10 s after loading: none of ours may be dropped
miss="$(grep -o 'tied lines tick by hand; this aircraft has no .*' "$OUT/wc-$MODE.fgfs.log" | grep -o 'controls/mga/[^ ,]*\|sim/mga-cockpit/[^ ,]*' | sort -u)"
[[ -z "$miss" ]] && echo "  PASS checklist-ties: every warrior-cockpit tie found its property" || echo "  FAIL checklist-ties: dropped: $miss"
echo "  checklist: $(grep -o 'mga-checklist: [0-9]* tied lines tick by hand.*' "$OUT/wc-$MODE.fgfs.log" | cut -c1-300 || true)"
[[ -z "$miss" ]] && grep -q "warrior-cockpit-probe: DONE pass=[0-9]* fail=0" "$OUT/wc-$MODE.fgfs.log"
