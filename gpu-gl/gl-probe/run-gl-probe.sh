#!/bin/bash
# Two-minute GPU check, no window and no flight: can this machine's Mesa compile and link every shader program of
# FlightGear next's HDR renderer? Runs the system Mesa as is, the system Mesa with GL raised to 4.3, and (if built)
# the Mesa in ~/opt the same two ways. Writes nothing outside ~/builds/gl-probe. Changes no driver or setting.
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
W=${GL_PROBE_DIR:-$HOME/builds/gl-probe}
FGDATA_COMMIT=7cf0276172b54ae1a3daf7570fdcc770550697e1   # FGData next, 2026-12-30
mkdir -p "$W"
D="$W/fgdata-next-shaders"
if [ ! -d "$D/.git" ]; then
  git clone -q --filter=blob:none --no-checkout https://gitlab.com/flightgear/fgdata.git "$D" || exit 1
  git -C "$D" sparse-checkout set --no-cone '/Shaders/' '/Effects/' '/Compositor/'
fi
if [ "$(git -C "$D" rev-parse HEAD 2>/dev/null)" != "$FGDATA_COMMIT" ]; then
  git -C "$D" fetch -q origin "$FGDATA_COMMIT" 2>/dev/null || git -C "$D" fetch -q origin
  git -C "$D" checkout -q --detach "$FGDATA_COMMIT" || exit 1
fi
# The fgfs-mga change that keeps compute work groups at 256 invocations (the Mali limit)
git -C "$D" reset -q --hard && git -C "$D" apply "$HERE/../fgdata-next-hdr-256-invocations.patch" || exit 1
cc -O1 -w -o "$W/glprobe" "$HERE/glprobe.c" -lEGL || { echo "could not build glprobe (needs libegl-dev)"; exit 1; }
python3 -I "$HERE/collect_programs.py" "$D" > "$W/programs.json" 2>/dev/null
python3 -I - "$W/programs.json" "$W/programs.list" <<'PY'
import json, sys
with open(sys.argv[2], "w") as f:
    for x in json.load(open(sys.argv[1])):
        f.write("#%s|%s\n" % (x["effect"], ",".join(x["defines"])))
        for s, p in x["files"]:
            f.write("%s %s\n" % (s, p))
        f.write("\n")
PY
OUT="$W/results-$(date +%Y%m%d-%H%M%S).txt"
RAISE=(env MESA_GL_VERSION_OVERRIDE=4.3FC MESA_GLSL_VERSION_OVERRIDE=430 MESA_EXTENSION_OVERRIDE=+GL_ARB_compute_shader)
run() {  # name, command...
  local name=$1; shift
  echo "== $name" | tee -a "$OUT"
  local t0=$SECONDS
  EGL_PLATFORM=surfaceless timeout ${GL_PROBE_TIMEOUT:-600} "$@" "$W/glprobe" "$D" "$W/programs.list" > "$W/last.txt" 2>&1
  local rc=$?
  cat "$W/last.txt" >> "$OUT"
  grep -m1 '^# ' "$W/last.txt"; grep '^FATAL' "$W/last.txt"
  if grep -q '^FATAL' "$W/last.txt"; then :
  elif grep -q '^# [0-9]* OK' "$W/last.txt"; then grep '^# [0-9]* OK' "$W/last.txt"
  else echo "STOPPED (exit $rc after $((SECONDS - t0)) s) while on: $(grep '^\.\.\. ' "$W/last.txt" | tail -1 | cut -c6-)" | tee -a "$OUT"; fi
  grep '^FAIL' "$W/last.txt" | grep -v "lacks .main\|unresolved reference" | cut -c1-160
}
{ uname -r; ls /sys/class/drm 2>/dev/null | tr '\n' ' '; echo; lsmod 2>/dev/null | grep -E '^(panthor|panfrost|mali_kbase|bifrost_kbase) ' ; } | tee -a "$OUT"
run "system Mesa" env
run "system Mesa, GL raised to 4.3" "${RAISE[@]}"
MP=${MESA_PREFIX:-$HOME/opt/mesa-26.2.8}
if [ -f "$MP/share/glvnd/egl_vendor.d/50_mesa.json" ]; then
  P=(env LD_LIBRARY_PATH="$MP/lib" LIBGL_DRIVERS_PATH="$MP/lib/dri" __EGL_VENDOR_LIBRARY_FILENAMES="$MP/share/glvnd/egl_vendor.d/50_mesa.json")
  run "Mesa in $MP" "${P[@]}"
  run "Mesa in $MP, GL raised to 4.3" "${P[@]}" MESA_GL_VERSION_OVERRIDE=4.3FC MESA_GLSL_VERSION_OVERRIDE=430 MESA_EXTENSION_OVERRIDE=+GL_ARB_compute_shader
fi
echo "Mesa: $( (glxinfo -B 2>/dev/null || true) | grep -m1 -i 'version:' | sed 's/^ *//')" | tee -a "$OUT"
echo "Full results: $OUT"
echo "How to read it: the 6 'lacks main'/'unresolved reference' fails are effects this probe can't assemble (they fail on every GPU)."
echo "Expected on the Mali with GL raised: only atmos-aerial-perspective-layered (geometry shader, unused when compute works) and ws30 (tessellation, World Scenery 3.0) fail."
