#!/bin/bash
# Builds one of the tests in this folder (testneondiff, testsignal or testrate) against an
# AeonWave source tree and runs it.
# Usage: [XML_PREFIX=dir] run-test.sh TEST AEONWAVE_TREE BUILD_DIR
#  XML_PREFIX: zeroxml install prefix (default ~/builds/aeonwave-prefix)
#  AEONWAVE_TREE: AeonWave source (e.g. ~/builds/aeonwave-fixed)
#  BUILD_DIR:     that tree's cmake build dir, already built (has libaax static lib)
# On an x86 PC, run it with RUNNER="qemu-aarch64 -L /usr/aarch64-linux-gnu" and
# CC=aarch64-linux-gnu-gcc against an ARM64 cross build.
set -euo pipefail
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
test="$1"; tree="$2"; build="$3"
case "$test" in testneondiff|testsignal|testrate) ;; *) echo "unknown test: $test" >&2; exit 2 ;; esac
CC="${CC:-cc}"
lib="$(find "$build" -maxdepth 2 -name 'libaax*.a' | head -1)"
[[ -n "$lib" ]] || { echo "no static libaax in $build" >&2; exit 2; }
xml="${XML_PREFIX:-$HOME/builds/aeonwave-prefix}"
xmllib="$(find "$xml" -name libzeroxml.a | head -1)"
out="$build/$test"
"$CC" -O2 -std=gnu11 -I"$tree" -I"$tree/base" -I"$tree/include" -I"$build" -I"$build/include" -I"$tree/src" \
   -I"$xml/include" -DHAVE_CONFIG_H -DNDEBUG "$here/$test.c" "$lib" ${xmllib:+"$xmllib"} -lm -lpthread -ldl -o "$out"
${RUNNER:-} "$out"
