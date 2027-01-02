#!/bin/bash
# Build plain FlightGear next (the HDR renderer) next to your 2024.1.x builds, which stay as they are:
# FlightGear's OpenSceneGraph fork, SimGear and FlightGear into ~/builds/fg-next/prefix, FGData next into
# ~/builds/fg-next/fgdata (with gpu-gl's 256-thread compute fix). No fgfs-mga patches or add-ons yet.
# Fly it with `fgfs-mga --next` (2-minute check). Nothing outside ~/builds/fg-next changes; never uses sudo.
# Usage: build-next.sh [stage...]  stages: deps osg sg fg data (default: all). Follow: tail -3 ~/builds/fg-next/status
# Undo: rm -r ~/builds/fg-next
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
W=${NEXT_WORK:-$HOME/builds/fg-next}
P=$W/prefix
JOBS=${JOBS:-3}            # the board is short on memory; more jobs swap
FLAGS=${NEXT_FLAGS:-"-O3 -march=armv8.2-a+fp16+dotprod -mtune=cortex-a76"}
OSG_C=9090931c7753db996744d5d94dc00c9928a1d509
SG_C=537a61d728bc20911b7883a8a195f39cb24eb3e6
FG_C=c8b30c2a8641c68742fc1ae26a5d6180d1970995
DATA_C=7cf0276172b54ae1a3daf7570fdcc770550697e1
mkdir -p "$W/src"
LOG=$W/build.log
st() { echo "$1 $(date '+%F %T')" >> "$W/status"; echo "######## $1 $(date +%T)" >> "$LOG"; }
fail() {  # also shows why on the screen, so one paste back is enough
  st "FAILED $1 (see $LOG)"
  { echo "FAILED $1. The reason, from $LOG:"
    local last; last=$(awk '/^######## start /{b=""} {b=b $0 "\n"} END{printf "%s", b}' "$LOG")   # this stage only
    if grep -q "CMake Error" <<<"$last"; then grep -A8 "CMake Error" <<<"$last" | head -40; else tail -15 <<<"$last"; fi
  } >&2
  exit 1
}
fetch() {  # dir url commit [sparse patterns...]
  local d=$1 u=$2 c=$3; shift 3
  local try
  if [[ ! -d "$d/.git" ]]; then
    # gitlab.com can drop a clone part way ("fetch-pack: invalid index-pack output", board Dec 31 2026): try 3 times,
    # removing a half-made folder (only ever one under $W) before each new try
    for try in 1 2 3; do
      git clone -q --filter=blob:none --no-checkout "$u" "$d" >> "$LOG" 2>&1 && break
      [[ -n "$W" && "$d" == "$W"/* && -d "$d" ]] && rm -rf -- "$d"
      (( try == 3 )) && return 1
      echo "clone of $u failed (try $try of 3); trying again in 20 s" >> "$LOG"; sleep 20
    done
    [[ $# -gt 0 ]] && { git -C "$d" sparse-checkout set --no-cone "$@" >> "$LOG" 2>&1 || return 1; }
  fi
  if ! git -C "$d" cat-file -e "$c^{commit}" 2>/dev/null; then
    for try in 1 2 3; do
      git -C "$d" fetch -q origin "$c" >> "$LOG" 2>&1 || git -C "$d" fetch -q origin >> "$LOG" 2>&1 && break
      (( try == 3 )) && return 1
      echo "fetch in $d failed (try $try of 3); trying again in 20 s" >> "$LOG"; sleep 20
    done
  fi
  if (( WARM )); then warm_blobs "$d" "$c" || return 1; fi
  for try in 1 2 3; do
    git -C "$d" checkout -q --detach "$c" >> "$LOG" 2>&1 && break
    (( try == 3 )) && return 1
    echo "checkout in $d failed (try $try of 3); trying again in 20 s" >> "$LOG"; sleep 20
  done
}
# FGData is a partial clone: its files (about 2 GB) download at checkout. In one piece, one dropped connection loses
# it all ("GnuTLS recv error", "could not fetch ... from promisor remote", board Dec 31 2026). So fetch the missing
# files a folder at a time first (the three biggest folders a sub-folder at a time), each tried 5 times; a rerun asks
# only for what is still missing. The checkout after it then finds everything here.
WARM=0
warm_blobs() {  # dir commit
  local d=$1 c=$2 mode type oid name q try n=0 miss
  local -a ents=()
  while IFS=$'\t' read -r mode name; do
    case "$name" in
      Aircraft) for q in ufo Generic Instruments Instruments-3d; do ents+=("$(git -C "$d" ls-tree "$c" "Aircraft/$q")"); done ;;
      AI|Models|Textures) while IFS= read -r q; do ents+=("$q"); done < <(git -C "$d" ls-tree "$c" "$name/") ;;
      *) ents+=("$mode"$'\t'"$name") ;;
    esac
  done < <(git -C "$d" ls-tree "$c")
  for q in "${ents[@]}"; do
    n=$((n+1))
    read -r mode type oid <<<"${q%%$'\t'*}"; name=${q#*$'\t'}
    [[ -n "$oid" ]] || continue
    if [[ "$type" == tree ]]; then miss=$(git -C "$d" rev-list --objects --missing=print "$oid" | sed -n 's/^?//p')
    else miss=$oid; fi
    [[ -n "$miss" ]] || continue
    for try in 1 2 3 4 5; do
      git -C "$d" -c fetch.negotiationAlgorithm=noop -c gc.auto=0 -c http.version=HTTP/1.1 fetch -q --no-tags \
        --no-write-fetch-head origin --stdin <<<"$miss" >> "$LOG" 2>&1 && break
      (( try == 5 )) && { echo "could not download FGData $name after 5 tries" >> "$LOG"; return 1; }
      echo "download of FGData $name broke off (try $try of 5); trying again in 20 s" >> "$LOG"; sleep 20
    done
    (( n % 20 == 0 )) && st "fgdata $n of ${#ents[@]} folders"
  done
  st "fgdata all ${#ents[@]} folders here"
  return 0
}
cmake_build() {  # name src build [cmake args...]
  local n=$1 s=$2 b=$3; shift 3
  cmake -S "$s" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$P" -DCMAKE_PREFIX_PATH="$P" \
    "-DCMAKE_C_FLAGS=$FLAGS" "-DCMAKE_CXX_FLAGS=$FLAGS" "-DCMAKE_INSTALL_RPATH=$P/lib" \
    "-DCMAKE_EXE_LINKER_FLAGS=-Wl,--no-as-needed" "$@" >> "$LOG" 2>&1 || fail "cmake $n"
  nice -n 10 ninja -C "$b" -j "$JOBS" -l 7 >> "$LOG" 2>&1 || fail "ninja $n"
  ninja -C "$b" install >> "$LOG" 2>&1 || fail "install $n"
}
stage() {
  case "$1" in
  deps)
    # Name only the Debian packages that are missing: a long apt line also pulls in -dev packages whose runtime
    # library the board holds at an older version, and apt then refuses the whole line (board, Dec 31 2026).
    local need=() p c
    declare -A CMD=([git]=git [cmake]=cmake [ninja]=ninja-build [c++]=g++ [pkg-config]=pkg-config)
    declare -A PC=([gl]=libgl-dev [x11]=libx11-dev [libpng]=libpng-dev [zlib]=zlib1g-dev [freetype2]=libfreetype-dev
      [libcurl]=libcurl4-openssl-dev [expat]=libexpat1-dev [liblzma]=liblzma-dev [libcares]=libc-ares-dev
      [pango]=libpango1.0-dev [cairo]=libcairo2-dev [harfbuzz]=libharfbuzz-dev [openal]=libopenal-dev)
    for c in git cmake ninja c++ pkg-config; do command -v "$c" >/dev/null || need+=("${CMD[$c]}"); done
    if command -v pkg-config >/dev/null; then
      for p in gl x11 libpng zlib freetype2 libcurl expat liblzma libcares pango cairo harfbuzz openal; do
        pkg-config --exists "$p" 2>/dev/null || need+=("${PC[$p]}")
      done
    fi
    [[ -f /usr/include/nlohmann/json.hpp ]] || need+=(nlohmann-json3-dev)
    [[ -d /usr/include/boost ]] || need+=(libboost-dev)
    if [[ ${#need[@]} -gt 0 ]]; then
      echo "Missing: ${need[*]}"
      echo "On Debian this installs them (you run it; this script never uses sudo):"
      echo "  sudo apt install ${need[*]}"
      exit 2
    fi
    local free; free=$(df -Pk "$W" | awk 'NR==2 {print int($4/1048576)}')
    (( free >= 10 )) || { echo "Need about 10 GB free in $W (sources, builds, 3.6 GB FGData); $free GB free."; exit 2; }
    st "deps ok" ;;
  osg)
    st "start osg"; fetch "$W/src/openscenegraph" https://gitlab.com/flightgear/openscenegraph.git $OSG_C || fail "fetch osg"
    cmake_build osg "$W/src/openscenegraph" "$W/src/openscenegraph/build" -DBUILD_OSG_APPLICATIONS=OFF -DBUILD_OSG_EXAMPLES=OFF
    st "done osg" ;;
  sg)
    st "start sg"; fetch "$W/src/simgear" https://gitlab.com/flightgear/simgear.git $SG_C || fail "fetch sg"
    cmake_build sg "$W/src/simgear" "$W/src/simgear/build" -DENABLE_TESTS=OFF -DENABLE_GDAL=OFF -DENABLE_VIDEO_RECORD=OFF
    st "done sg" ;;
  fg)
    st "start fg"; fetch "$W/src/flightgear" https://gitlab.com/flightgear/flightgear.git $FG_C || fail "fetch fg"
    # BUILD_TESTING=OFF: test_positionedQueryNasal.cxx (a raw string inside a #define) does not compile with gcc 12
    # CMAKE_MODULE_PATH: SimGear's installed config asks for c-ares, and Debian 12's libc-ares-dev ships no CMake
    # config for it, so FlightGear borrows SimGear's own Findc-ares.cmake (board, Dec 31 2026)
    cmake_build fg "$W/src/flightgear" "$W/src/flightgear/build" "-DCMAKE_MODULE_PATH=$W/src/simgear/CMakeModules" -DENABLE_QT=OFF -DBUILD_TESTING=OFF -DENABLE_SWIFT=OFF -DENABLE_SENTRY=OFF \
      -DENABLE_VR=OFF -DFG_DATA_DIR="$W/fgdata"
    st "done fg" ;;
  data)
    st "start data"
    WARM=1 fetch "$W/fgdata" https://gitlab.com/flightgear/fgdata.git $DATA_C '/*' '!/Aircraft/*' '/Aircraft/ufo/' '/Aircraft/Generic/' \
      '/Aircraft/Instruments/' '/Aircraft/Instruments-3d/' || fail "fetch fgdata"
    git -C "$W/fgdata" reset -q --hard && git -C "$W/fgdata" apply "$HERE/../gpu-gl/fgdata-next-hdr-256-invocations.patch" \
      || fail "fgdata patch"
    st "done data" ;;
  *) fail "unknown stage $1" ;;
  esac
}
ALL=0; [[ $# -eq 0 ]] && { ALL=1; set -- deps osg sg fg data; }
for s in "$@"; do stage "$s"; done
if (( ALL )); then
  st "ALL DONE"
  echo "FlightGear next is in $P (FGData $W/fgdata). Fly it: fgfs-mga --next"
fi
