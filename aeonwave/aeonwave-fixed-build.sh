#!/bin/bash
# Builds AeonWave with the NEON fixes (fmadd + neon64), the mixer-thread signal fix, the WAV tag-parser fix and the
# in-memory sound rate fix (slow Red Griffin ATC voices) into ~/builds/aeonwave-fixed (a copy of ~/builds/aeonwave) and puts
# the library in ~/builds/aeonwave-fixed-prefix/lib/aarch64-linux-gnu. The original tree and prefix stay as they are.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec > "$HOME/builds/aeonwave-fixed-build.log" 2>&1
set -Eeuo pipefail
# fgfs maps this library; replacing it under a running sim can crash it
if pgrep -x fgfs >/dev/null; then echo "ERROR: FlightGear is running; close it and run this again" >&2; exit 1; fi
cd "$HOME/builds"
[[ -d aeonwave && ! -L aeonwave ]] || {
  echo "ERROR: expected source directory $HOME/builds/aeonwave is missing or is a symlink" >&2
  exit 1
}
bash "$SCRIPT_DIR/preserve-build-copy.sh" "$HOME/builds/aeonwave-fixed"
mkdir aeonwave-fixed
tar -C aeonwave --exclude=./build -cf - . | tar -C aeonwave-fixed -xf -
python3 "$SCRIPT_DIR/aeonwave-fmadd-fix.py" "$HOME/builds/aeonwave-fixed"
python3 "$SCRIPT_DIR/aeonwave-wavlist-fix.py" "$HOME/builds/aeonwave-fixed"
python3 "$SCRIPT_DIR/aeonwave-wavlist-fix2.py" "$HOME/builds/aeonwave-fixed"
python3 "$SCRIPT_DIR/aeonwave-wavlist-fix3.py" "$HOME/builds/aeonwave-fixed"
python3 "$SCRIPT_DIR/aeonwave-meta-fix.py" "$HOME/builds/aeonwave-fixed"
python3 "$SCRIPT_DIR/aeonwave-signal-fix.py" "$HOME/builds/aeonwave-fixed"
python3 "$SCRIPT_DIR/aeonwave-rate-fix.py" "$HOME/builds/aeonwave-fixed"
python3 "$SCRIPT_DIR/aeonwave-neon64-fix.py" "$HOME/builds/aeonwave-fixed"
cd aeonwave-fixed
nice -n 19 cmake -S . -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=$HOME/builds/aeonwave-fixed-prefix \
  -DXML_INCLUDE_DIR=$HOME/builds/aeonwave-prefix/include -DXML_LIBRARY=$HOME/builds/aeonwave-prefix/lib64/libzeroxml.a
nice -n 19 cmake --build build -j3 --target aax
L=$HOME/builds/aeonwave-fixed-prefix/lib/aarch64-linux-gnu
mkdir -p "$L"
# keep the library that is being replaced, so it can be put back (see ROLLBACK.md)
if [[ -f "$L/libaax.so.4.0.0" ]]; then
  cp -p "$L/libaax.so.4.0.0" "$L/libaax.so.4.0.0.before-$(date +%Y%m%d-%H%M%S)"
fi
cp -p build/libaax.so.4.0.0 "$L/.libaax.so.4.0.0.new" && mv -f "$L/.libaax.so.4.0.0.new" "$L/libaax.so.4.0.0"   # new file, so a sim that starts meanwhile never reads half a library
cp -P build/libaax.so build/libaax.so.4 "$L"/
ls -la "$L"
echo BUILT
