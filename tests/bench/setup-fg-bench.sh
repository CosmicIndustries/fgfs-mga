#!/usr/bin/env bash
# Build a headless FlightGear 2024.1.7 test bench that matches the ROCK 5B+ (fgfs-mga, GPL-2.0-or-later).
#
#   bash setup-fg-bench.sh            # everything, about 15 minutes on 4 cores
#   bash setup-fg-bench.sh STEP...    # deps sources patch simgear flightgear fgdata pa28 home
#   EXTRA_PATCHES="x.patch" bash setup-fg-bench.sh   # also a repo patch the board has not built yet
#
# For cloud sessions and CI on Ubuntu 24.04 (x86_64 or arm64) with sudo. Never run it on the board:
# the board already has the real thing in ~/builds and ~/.fgfs.
#
# What it makes, under BENCH (default ~/fgbench):
#   simgear-2024.1.7, flightgear-2024.1.7   upstream tag 2024.1.7, the same commits as
#                                           flightgear-2024.1.7/UPSTREAM.txt, with the repo's patch stack
#   prefix-openal                           SimGear install (static, like the board)
#   fgdata_2024_1                           official FlightGear 2024.1.7 data, SHA-256 checked
#   home/                                   a fake $HOME laid out like the board's:
#       .fgfs/fgdata_2024_1 -> ../../fgdata_2024_1
#       .fgfs/Aircraft/PA28                 FGAddon PA28 with pa28-realism.py and pa28-gauges.py applied
#       builds/flightgear-2024.1.7/build/src/Main/fgfs -> the bench build
#       .config/fgfs-mga/config             no sound card, no stick, no sky overlay, no TerraSync
#   fgfs-mga                                a clone of the repo (or FGFS_MGA_SRC, a checkout you already have)
#   venv                                    matplotlib for the flight plots
# Then fly with fly-pattern.sh. Nothing outside BENCH is changed except apt packages (step deps).
#
# Differences from the board, on purpose or unavoidable:
#   - OpenAL build only, run with --disable-sound (no sound card). The AeonWave build is aarch64 libaax.
#   - Sentry crash reporting and VR are off (no Sentry SDK / OpenXR here); neither changes the sim.
#   - x86_64 builds use the compiler's default tuning, not the board's -march=armv8.2-a flags.
#   - Scenery: only what fgdata ships (Hawaii, Iceland) unless TerraSync's hosts are reachable, so
#     the default field is PHNL, not KEZM. Copy a TerraSync tile into home/.fgfs/TerraSync to fly elsewhere.
set -Eeuo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BENCH="${BENCH:-$HOME/fgbench}"
JOBS="${JOBS:-$(nproc)}"
# FG_TAG=2024.1.8 builds the 2024.1.8 port (flightgear-2024.1.8/, with its whole launcher stack) instead of 2024.1.7.
TAG="${FG_TAG:-2024.1.7}"
case "$TAG" in
  2024.1.7)
    SG_COMMIT=c903a7b790473f14e196fbec91d5ecd828f7d386
    FG_COMMIT=7241807173248abd838e2ab11337fbc5b2ae20b0
    FGDATA_SHA256=46e831109911a067f34b7b14d01f8a2fce8a783c84738e8e203760ceb3406ac4 ;;
  2024.1.8)
    SG_COMMIT=8833cf192dbf30a853499ca12014113db3852c49
    FG_COMMIT=8d633054a15089fd2dbe8f6034f36942815185eb
    FGDATA_SHA256=82f9e66f66c276ffc131e6a45f257007fb638b6990938d1cf56a93156c19e182 ;;
  *) echo "ERROR: FG_TAG must be 2024.1.7 or 2024.1.8" >&2; exit 64 ;;
esac
FGDATA_URL="https://sourceforge.net/projects/flightgear/files/release-2024.1/FlightGear-$TAG-data.txz/download"
# FGAddon PA28 at a fixed revision. svn.code.sf.net is often unreachable from sandboxes, so this takes
# SourceForge's snapshot zip of the same path. PA28_ZIP=/path/PA28.zip uses a copy you already have.
PA28_REV="${PA28_REV:-21935}"
PA28_SNAPSHOT="https://sourceforge.net/code-snapshots/svn/f/fl/flightgear/fgaddon/flightgear-fgaddon-r${PA28_REV}-trunk-Aircraft-PA28.zip"
PA28_PAGE="https://sourceforge.net/p/flightgear/fgaddon/${PA28_REV}/tarball?path=/trunk/Aircraft/PA28"
REPO_URL="${FGFS_MGA_URL:-https://github.com/CosmicIndustries/fgfs-mga}"

log() { printf '\n==== %s  %s\n' "$(date -u +%H:%M:%S)" "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
mkdir -p "$BENCH/dl"
# The fgfs-mga checkout to build from: FGFS_MGA_SRC, else the checkout this script sits in
# (tests/bench/), else a fresh clone in BENCH.
if [[ -z "${FGFS_MGA_SRC:-}" && -f "$HERE/../../flightgear-2024.1.7/UPSTREAM.txt" ]]; then
  FGFS_MGA_SRC="$(cd "$HERE/../.." && pwd)"
fi
REPO="${FGFS_MGA_SRC:-$BENCH/fgfs-mga}"
P="$REPO/flightgear-$TAG"

step_deps() {
  log "apt packages"
  sudo DEBIAN_FRONTEND=noninteractive apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
    git curl unzip ca-certificates python3-venv cmake ninja-build g++ pkg-config \
    libopenscenegraph-dev openscenegraph libplib-dev libboost-dev libopenal-dev libcurl4-openssl-dev \
    zlib1g-dev libexpat1-dev liblzma-dev libudev-dev libdbus-1-dev libevent-dev libsqlite3-dev \
    qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev qt6-svg-dev \
    qt6-tools-dev qt6-tools-dev-tools qt6-l10n-tools libqt6opengl6-dev libqt6svg6-dev \
    qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-window \
    qml6-module-qtqml-workerscript qml6-module-qtquick-layouts qml6-module-qtquick-dialogs \
    libgl-dev libglu1-mesa-dev freeglut3-dev libxrandr-dev libxinerama-dev libxi-dev \
    xvfb xauth mesa-utils libgl1-mesa-dri dbus dbus-x11 libspeex-dev libspeexdsp-dev libgsm1-dev \
    libjpeg-dev libpng-dev
}

step_sources() {
  if [[ -z "${FGFS_MGA_SRC:-}" && ! -d "$REPO/.git" ]]; then
    log "clone fgfs-mga"; git clone --depth 1 "$REPO_URL" "$REPO"
  fi
  [[ -f "$P/flightgear-mga-on-$TAG.patch" ]] || die "no patch stack in $P"
  for pair in "simgear $SG_COMMIT" "flightgear $FG_COMMIT"; do
    set -- $pair
    local d="$BENCH/$1-$TAG"
    if [[ ! -d "$d/.git" ]]; then
      log "clone $1 $TAG"
      git clone -q --depth 1 --branch "$TAG" "https://gitlab.com/flightgear/$1.git" "$d"
    fi
    [[ "$(git -C "$d" rev-parse "$TAG^{commit}")" == "$2" ]] || die "$1 tag $TAG is not $2 (the board's commit)"
  done
}

step_patch() {
  local sg="$BENCH/simgear-$TAG" fg="$BENCH/flightgear-$TAG"
  if ! git -C "$sg" rev-parse -q --verify refs/heads/mga-$TAG >/dev/null; then
    log "patch SimGear"
    git -C "$sg" switch -q -c "mga-$TAG"
    git -C "$sg" apply "$P/simgear-mga-on-$TAG.patch" "$P/simgear-sky-sun-color.patch" "$P/simgear-sky-moon-place.patch"
    git -C "$sg" -c user.name=bench -c user.email=bench@localhost commit -qam "fgfs-mga patch stack"
  fi
  if ! git -C "$fg" rev-parse -q --verify refs/heads/mga-$TAG >/dev/null; then
    log "patch FlightGear"
    git -C "$fg" switch -q -c "mga-$TAG"
    git -C "$fg" apply "$P/flightgear-mga-on-$TAG.patch"
    tar -xzf "$P/flightgear-new-files.tgz" -C "$fg"
    git -C "$fg" apply "$P/flightgear-sky-sun-moon-distance.patch"
    git -C "$fg" apply "$P/flightgear-sky-texture-path.patch"
    if [[ "$TAG" == 2024.1.7 ]]; then
      (cd "$fg" && patch -p1 -s --forward < "$P/flightgear-launcher-carrier-search.patch")
    else   # the 2024.1.8 port is built whole on the board, so the bench takes the whole launcher stack too
      FG="$fg" BACKUPS="$BENCH/launcher-backups" bash "$P/apply-launcher-menu.sh"
    fi
    # Patches that are in the repo but not yet built on the board stay out unless asked for, so the
    # bench matches the board. A package testing a new patch names it: EXTRA_PATCHES="a.patch b.patch"
    # (file names in flightgear-2024.1.7/, applied with patch -p1 in the FlightGear tree, in order).
    local f
    for f in ${EXTRA_PATCHES:-}; do
      log "extra patch $f"; (cd "$fg" && patch -p1 -s --forward < "$P/$f")
    done
    git -C "$fg" add -A
    git -C "$fg" -c user.name=bench -c user.email=bench@localhost commit -qm "fgfs-mga patch stack"
  fi
}

step_simgear() {
  log "build SimGear ($JOBS jobs)"
  local sg="$BENCH/simgear-$TAG"
  cmake -S "$sg" -B "$sg/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$BENCH/prefix-openal" \
    -DSIMGEAR_SHARED=OFF -DENABLE_SIMD=ON -DENABLE_TESTS=OFF -DUSE_AEONWAVE=OFF > "$BENCH/sg-cmake.log"
  ninja -C "$sg/build" -j "$JOBS" > "$BENCH/sg-build.log" || { tail -30 "$BENCH/sg-build.log"; die "SimGear build failed"; }
  ninja -C "$sg/build" install > /dev/null
}

step_flightgear() {
  log "build FlightGear ($JOBS jobs; about 6 minutes on 4 cores)"
  local fg="$BENCH/flightgear-$TAG" pfx="$BENCH/prefix-openal"
  # the launcher's English text comes from FGData's Translations, like the board's build.sh (when fgdata is already here)
  local tr=(); [[ -f "$BENCH/fgdata_2024_1/Translations/en_US/FlightGear-Qt.xlf" ]] && tr=("-DTRANSLATIONS_SRC_DIR=$BENCH/fgdata_2024_1/Translations")
  cmake -C "$P/fg-openal-init.cmake" -S "$fg" -B "$fg/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$pfx" "-DCMAKE_PREFIX_PATH=$pfx" -DSimGear_DIR="$pfx/lib/cmake/SimGear" ${tr[@]+"${tr[@]}"} > "$BENCH/fg-cmake.log"
  ninja -C "$fg/build" -j "$JOBS" > "$BENCH/fg-build.log" || { tail -30 "$BENCH/fg-build.log"; die "FlightGear build failed"; }
  [[ -x "$fg/build/src/Main/fgfs" ]] || die "no fgfs after the build"
}

step_fgdata() {
  [[ -f "$BENCH/fgdata_2024_1/version" ]] && { log "fgdata already there ($(cat "$BENCH/fgdata_2024_1/version"))"; return; }
  local arc="$BENCH/dl/FlightGear-$TAG-data.txz"
  log "download fgdata $TAG (1.9 GB)"
  curl -fL --retry 8 --retry-all-errors -C - -s -o "$arc" "$FGDATA_URL"
  bash "$P/install-fgdata-safe.sh" "$arc" "$BENCH/fgdata_2024_1" "$FGDATA_SHA256"
}

step_pa28() {
  local home="$BENCH/home" zip="${PA28_ZIP:-$BENCH/dl/PA28-r$PA28_REV.zip}"
  [[ -f "$home/.fgfs/Aircraft/PA28/PA28-161-160-set.xml" ]] && { log "PA28 already installed"; return; }
  if [[ ! -s "$zip" ]]; then
    log "download FGAddon PA28 r$PA28_REV (SourceForge snapshot)"
    local jar="$BENCH/dl/sf.cookies" page="$BENCH/dl/sf-page.html" tok
    for _ in $(seq 1 20); do
      if curl -fsSL -o "$zip" "$PA28_SNAPSHOT" 2>/dev/null && unzip -tq "$zip" >/dev/null 2>&1; then break; fi
      rm -f "$zip"
      # ask SourceForge to (re)make the snapshot: open its page, then submit its form
      curl -sSL -c "$jar" -b "$jar" -o "$page" "$PA28_PAGE"
      tok="$(grep -o 'name="_csrf_token" type="hidden" value="[^"]*"' "$page" | head -1 | sed 's/.*value="//;s/"$//')"
      [[ -n "$tok" ]] && curl -sSL -c "$jar" -b "$jar" -o /dev/null --data-urlencode "path=/trunk/Aircraft/PA28" \
        --data-urlencode "_csrf_token=$tok" "https://sourceforge.net/p/flightgear/fgaddon/${PA28_REV}/tarball"
      sleep 15
    done
    [[ -s "$zip" ]] || die "could not get the PA28 snapshot; download it in a browser from $PA28_PAGE and set PA28_ZIP"
  fi
  local tmp; tmp="$(mktemp -d "$BENCH/dl/pa28.XXXXXX")"
  unzip -q "$zip" -d "$tmp"
  local src; src="$(dirname "$(find "$tmp" -maxdepth 2 -name PA28-161-160-set.xml | head -1)")"
  [[ -f "$src/PA28-161-160-set.xml" ]] || die "PA28 zip has no PA28-161-160-set.xml"
  mkdir -p "$home/.fgfs/Aircraft"
  mv "$src" "$home/.fgfs/Aircraft/PA28"
  rm -rf -- "$tmp"
  log "board realism fixes on the Warrior"
  python3 -I "$REPO/launcher/aircraft/pa28-realism.py" "$home/.fgfs/Aircraft/PA28"
  python3 -I "$REPO/launcher/aircraft/pa28-gauges.py" "$home/.fgfs/Aircraft/PA28"
}

step_home() {
  log "fake board home in $BENCH/home"
  local home="$BENCH/home"
  mkdir -p "$home/.fgfs/Export/bench" "$home/.config/fgfs-mga" "$home/builds/flightgear-$TAG/build/src/Main"
  ln -sfn "$BENCH/fgdata_2024_1" "$home/.fgfs/fgdata_2024_1"
  ln -sfn "$BENCH/flightgear-$TAG/build/src/Main/fgfs" "$home/builds/flightgear-$TAG/build/src/Main/fgfs"
  [[ "$REPO" == "$BENCH/fgfs-mga" ]] || ln -sfn "$REPO" "$BENCH/fgfs-mga"
  cat > "$home/.config/fgfs-mga/config" <<'EOF'
# Cloud test bench (setup-fg-bench.sh): no sound card, no stick, no screen, scenery from fgdata only
AUDIO_FIX=0
OUTPUT_WAKE=0
CONTROLS_CHECK=0
FFB=0
SKY=0
LIVE_SKY=0
PHOTOSCENERY=0
MEM_PROTECT=0
INPUT_MODE=off
TERRASYNC=0
AUDIO_QUANTUM=0
DEFAULT_AIRPORT=PHNL
EOF
  if [[ "$TAG" != 2024.1.7 ]]; then   # fgfs-mga flies the 2024.1.7 build unless the config points elsewhere
    printf 'FGFS_BIN_NEW="$HOME/builds/flightgear-%s/build/src/Main/fgfs"\n' "$TAG" >> "$home/.config/fgfs-mga/config"
  fi
  if [[ ! -x "$BENCH/venv/bin/python" ]]; then python3 -m venv "$BENCH/venv"; fi
  "$BENCH/venv/bin/pip" install -q matplotlib || echo "matplotlib not installed: flights run, plots are skipped"
  local scratch; scratch="$(mktemp -d)"   # a throwaway home, so the version check leaves no lock file
  log "check: $(HOME="$scratch" timeout 120 xvfb-run -a "$home/builds/flightgear-$TAG/build/src/Main/fgfs" --fg-root="$BENCH/fgdata_2024_1" --version 2>&1 | grep -m1 'FlightGear version' || echo 'fgfs did not start')"
  rm -rf -- "$scratch"
}

steps=("$@"); [[ ${#steps[@]} -eq 0 ]] && steps=(deps sources patch simgear flightgear fgdata pa28 home)
for s in "${steps[@]}"; do
  case "$s" in
    deps|sources|patch|simgear|flightgear|fgdata|pa28|home) "step_$s" ;;
    *) die "unknown step $s" ;;
  esac
done
log "bench ready: fly with  BENCH=$BENCH bash $HERE/fly-pattern.sh"
