#!/bin/bash
# Rebuilds AeonWave for ARM64 from upstream (the commit in ../UPSTREAM.txt) with every
# fix script that aeonwave-fixed-build.sh applies, then runs, under qemu:
#   testneondiff  every NEON routine the ARM64 build switches on, against the C version
#   testsignal    the mixer-thread stop that froze FlightGear
#   testrate      in-memory sounds (Red Griffin ATC voices) keeping their sample rate
#   upstream's own testarch2d / test3dmath / testmatrix / testc11threads
# Also checks that the tests catch the bugs: the unfixed build must FAIL all three.
# Needs: gcc-aarch64-linux-gnu g++-aarch64-linux-gnu qemu-user cmake git python3 (an x86 PC or CI).
# Usage: run-arm64-checks.sh [WORKDIR]   (default: a new temp dir)
set -euo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
aw="$(dirname "$here")"
work="${1:-$(mktemp -d)}"
mkdir -p "$work"; cd "$work"
commit="$(awk '/^aeonwave:/{print $2}' "$aw/UPSTREAM.txt")"
zx_commit="${ZEROXML_COMMIT:-}"

cat > aarch64.cmake <<CM
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR aarch64)
set(CMAKE_C_COMPILER aarch64-linux-gnu-gcc)
set(CMAKE_CXX_COMPILER aarch64-linux-gnu-g++)
set(CMAKE_FIND_ROOT_PATH /usr/aarch64-linux-gnu $work/xprefix)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_CROSSCOMPILING_EMULATOR qemu-aarch64;-L;/usr/aarch64-linux-gnu)
CM

[[ -d zeroxml ]] || git clone -q https://github.com/adalinbv/zeroxml.git
[[ -z "$zx_commit" ]] || git -C zeroxml checkout -q "$zx_commit"
grep -q '^#include <stdint.h>' zeroxml/src/xml.c || sed -i '1i #include <stdint.h>' zeroxml/src/xml.c   # upstream misses it
if [[ ! -f xprefix/lib64/libzeroxml.a ]]; then
  cmake -S zeroxml -B zeroxml/build-a64 -DCMAKE_TOOLCHAIN_FILE="$work/aarch64.cmake" -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX="$work/xprefix" >/dev/null
  cmake --build zeroxml/build-a64 -j"$(nproc)" >/dev/null && cmake --install zeroxml/build-a64 >/dev/null
fi

[[ -d aax ]] || git clone -q https://github.com/adalinbv/aax.git
git -C aax checkout -q "$commit"

build() {   # build TREE
  local tree="$1"
  cmake -S "$tree" -B "$tree/build-a64" -DCMAKE_TOOLCHAIN_FILE="$work/aarch64.cmake" -DCMAKE_BUILD_TYPE=Release \
        -DXML_INCLUDE_DIR="$work/xprefix/include" -DXML_LIBRARY="$work/xprefix/lib64/libzeroxml.a" >/dev/null
  cmake --build "$tree/build-a64" -j"$(nproc)" >"$tree.build.log" 2>&1 || { tail -30 "$tree.build.log"; exit 1; }
}
fresh() {   # fresh DIR: clean copy of upstream at the pinned commit, inside WORKDIR
  local dir="$1"
  rm -rf "${work:?}/$dir"; mkdir "$work/$dir"; git -C aax archive "$commit" | tar -C "$work/$dir" -xf -
}

fresh unfixed
fresh fixed
for s in fmadd-fix wavlist-fix wavlist-fix2 wavlist-fix3 meta-fix signal-fix rate-fix neon64-fix; do
  python3 -I "$aw/aeonwave-$s.py" "$work/fixed"
done
build unfixed; build fixed

export XML_PREFIX="$work/xprefix" CC=aarch64-linux-gnu-gcc RUNNER="qemu-aarch64 -L /usr/aarch64-linux-gnu"
status=0
echo "== unfixed upstream (all three tests must FAIL, proving they catch the bugs)"
out="$(bash "$here/run-test.sh" testneondiff "$work/unfixed" "$work/unfixed/build-a64" 2>/dev/null || true)"
if [[ "$(tail -1 <<<"$out")" == FAILED:* ]]; then echo "neondiff: fails as expected"; else echo "neondiff did NOT catch the upstream bugs"; status=1; fi
out="$(bash "$here/run-test.sh" testsignal "$work/unfixed" "$work/unfixed/build-a64" 2>/dev/null || true)"
if [[ "$(tail -1 <<<"$out")" == FAILED ]]; then echo "signaltest: fails as expected"; else echo "signaltest did NOT catch the upstream bug"; status=1; fi
out="$(TMPDIR="$work" bash "$here/run-test.sh" testrate "$work/unfixed" "$work/unfixed/build-a64" 2>/dev/null || true)"
if [[ "$(tail -1 <<<"$out")" == FAILED ]]; then echo "ratetest: fails as expected"; else echo "ratetest did NOT catch the upstream bug"; status=1; fi
echo "== fixed build"
bash "$here/run-test.sh" testneondiff "$work/fixed" "$work/fixed/build-a64" 2>/dev/null || status=1
bash "$here/run-test.sh" testsignal "$work/fixed" "$work/fixed/build-a64" 2>/dev/null || status=1
TMPDIR="$work" bash "$here/run-test.sh" testrate "$work/fixed" "$work/fixed/build-a64" 2>/dev/null || status=1
for t in testarch2d test3dmath testmatrix testc11threads; do
  if (cd "$work/fixed/build-a64/test" && timeout 600 $RUNNER "./$t" >"$work/$t.log" 2>&1); then echo "$t: ok"; else echo "$t: FAIL (see $work/$t.log)"; status=1; fi
done
[[ $status = 0 ]] && echo "ALL ARM64 CHECKS PASSED" || echo "ARM64 CHECKS FAILED"
exit $status
