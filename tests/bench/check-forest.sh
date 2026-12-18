#!/usr/bin/env bash
# Bench check of the forest canopy objects (world/scenery/fgfs_mga_forest.py) in a running FlightGear.
#   bash tests/bench/check-forest.sh RUN
# 1. probe: FlightGear samples its own terrain on a grid over central Oahu (fg-terrain-probe add-on)
# 2. makes canopy objects for a TEST polygon there (tests/bench/forest-test.geojson, not real forest data)
#    into ~/fgbench/home/.fgfs/fgfs-mga-scenery
# 3. two screenshots from 40 km south at 15,000 ft (DRAW=1): with and without the canopy objects
# Prints how many pixels differ between them and any model-loading errors. About 6 minutes.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"; BH="$BENCH/home"
RUN="${1:?usage: check-forest.sh RUN}"
[[ "$RUN" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "RUN may use letters, digits, . _ - only" >&2; exit 64; }
OUT="$BH/.fgfs/Export/bench"; MS="$BH/.fgfs/fgfs-mga-scenery"; mkdir -p "$OUT"
S=21.44; W=-158.08; N=21.54; E=-157.96            # probe box (covers the test polygon)
fg() {   # fg NAME ADDON LAT LON [fgfs options...]
  local name="$1" addon="$2" lat="$3" lon="$4"; shift 4
  HOME="$BH" timeout 900 dbus-run-session -- xvfb-run -a -s "-screen 0 1024x768x24" \
    bash "$REPO/launcher/src/fgfs-mga" warrior fast "--lat=$lat" "--lon=$lon" --addons "$addon" -- \
    --disable-sound --timeofday=noon --disable-real-weather-fetch --log-level=info --disable-terrasync \
    "--prop:/sim/bench/run-name=$name" "$@" > "$OUT/$name.launcher.txt" 2>&1
  cp "$BH/.fgfs/fgfs.log" "$OUT/$name.fgfs.log" 2>/dev/null
}
rm -rf -- "$MS/Objects"
echo "1/3 terrain probe"
rm -f "$OUT/$RUN-terrain.csv"
fg "$RUN-probe" "$REPO/world/scenery/fg-terrain-probe" 21.49 -158.02 --altitude=8000 --in-air \
  --heading=0 --vc=120 --visibility-miles=40 --geometry=320x240 \
  --prop:/sim/terrain-probe/south=$S --prop:/sim/terrain-probe/west=$W --prop:/sim/terrain-probe/north=$N \
  --prop:/sim/terrain-probe/east=$E --prop:/sim/terrain-probe/step-deg=0.005 \
  "--prop:/sim/terrain-probe/out=bench/$RUN-terrain.csv" --prop:bool:/sim/terrain-probe/exit=true \
  --prop:/sim/freeze/master=true
grep "terrain-probe:" "$OUT/$RUN-probe.fgfs.log" | tail -1
[[ -s "$OUT/$RUN-terrain.csv" ]] || { echo "probe wrote nothing"; exit 1; }
echo "2/3 canopy objects"
python3 -I "$REPO/world/scenery/fgfs_mga_forest.py" "$HERE/forest-test.geojson" "$OUT/$RUN-terrain.csv" "$MS" \
  --source "fgfs-mga bench test polygon, not real data" || exit 1
find "$MS/Objects" -name '*.stg' -exec sh -c 'echo "  $1: $(wc -l < "$1") object lines"' _ {} \;
echo "3/3 screenshots from 40 km south, 15,000 ft"
view=(--altitude=15000 --in-air --heading=0 --vc=150 --visibility=120000 --prop:/environment/config/presets/visibility-m-override=1
      --geometry=1024x768 --fov=40 --prop:/sim/current-view/pitch-offset-deg=-12
      --prop:/sim/rendering/draw-mask/aircraft=false --prop:/sim/bench/shot-wait-s=60)
shoot() {   # shoot NAME: newest screenshot after the run -> $OUT/NAME.png
  local before; before="$(ls -t "$OUT"/*.png 2>/dev/null | head -1)"
  fg "$1" "$HERE/addons/bench-shot" 21.13 -158.02 "${view[@]}"
  local shot; shot="$(ls -t "$OUT"/fgfs-*.png "$OUT"/*-20*.png 2>/dev/null | head -1)"
  [[ -n "$shot" && "$shot" != "$before" ]] && mv -f "$shot" "$OUT/$1.png" && echo "  $1.png"
}
shoot "$RUN-with"
mv "$MS/Objects" "$MS/Objects.off"
shoot "$RUN-without"
mv "$MS/Objects.off" "$MS/Objects"
grep -h -i "forest_.*\(fail\|error\|cannot\|could not\)\|Failed to load.*forest" "$OUT/$RUN-with.fgfs.log" | head -5
python3 - "$OUT/$RUN-with.png" "$OUT/$RUN-without.png" <<'EOF'
import sys
try:
    from PIL import Image, ImageChops
except ImportError:
    sys.exit("install pillow to compare the screenshots")
a, b = (Image.open(p).convert("RGB") for p in sys.argv[1:3])
d = ImageChops.difference(a, b).convert("L").point(lambda v: 255 if v > 24 else 0)
n = sum(1 for v in d.getdata() if v)
box = d.getbbox()
print(f"pixels that differ: {n} of {a.width * a.height} ({100.0 * n / (a.width * a.height):.2f} %), in box {box}")
d.save(sys.argv[1].replace("-with.png", "-diff.png"))
EOF
