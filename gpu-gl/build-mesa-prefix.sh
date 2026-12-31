#!/bin/bash
# Build Mesa 26.2.8 (Panfrost GL, PanVK, Zink, llvmpipe) into ~/opt/mesa-26.2.8. Nothing system-wide changes:
# the system Mesa stays in use; only programs started through mesa-env.sh see this one.
# Undo: rm -r ~/opt/mesa-26.2.8 ~/builds/mesa-26.2.8   (log: ~/builds/mesa-26.2.8/build.log)
set -euo pipefail
V=26.2.8
SHA=58878dbad3a4bf7ec29639f5db8e2905631a52169729282a2f2614adf3cecbcf
URL=http://archive.ubuntu.com/ubuntu/pool/main/m/mesa/mesa_$V.orig.tar.xz   # Mesa's release tarball, as Ubuntu ships it
PREFIX=${MESA_PREFIX:-$HOME/opt/mesa-$V}
W=${MESA_WORK:-$HOME/builds/mesa-$V}
JOBS=${JOBS:-3}
need=()
for c in meson ninja pkg-config bison flex glslangValidator python3 cc c++; do command -v $c >/dev/null || need+=("$c"); done
python3 -c 'import mako, yaml' 2>/dev/null || need+=("python3-mako python3-yaml")
for p in libdrm expat zlib libzstd x11-xcb xcb-dri3 xcb-present xshmfence xrandr wayland-client wayland-protocols libelf; do
  pkg-config --exists $p 2>/dev/null || need+=("$p")
done
command -v llvm-config >/dev/null || ls /usr/bin/llvm-config-* >/dev/null 2>&1 || need+=("llvm")
if [ ${#need[@]} -gt 0 ]; then
  echo "Missing build tools/libraries: ${need[*]}"
  echo "On Debian/Ubuntu this installs them (you run it; this script never uses sudo):"
  echo "  sudo apt install meson ninja-build pkg-config bison flex glslang-tools python3-mako python3-yaml libdrm-dev libexpat1-dev zlib1g-dev libzstd-dev libx11-xcb-dev libxcb-dri3-dev libxcb-present-dev libxshmfence-dev libxrandr-dev libxxf86vm-dev libxcb-randr0-dev libxcb-sync-dev libxcb-glx0-dev libxcb-xfixes0-dev libxcb-shm0-dev libwayland-dev wayland-protocols libwayland-egl-backend-dev libelf-dev llvm-dev libclang-dev clang libclc-dev libllvmspirvlib-dev llvm-spirv spirv-tools"
  exit 2
fi
mkdir -p "$W"; cd "$W"
[ -f mesa_$V.orig.tar.xz ] || curl -fL -o mesa_$V.orig.tar.xz "$URL"
echo "$SHA  mesa_$V.orig.tar.xz" | sha256sum -c -
[ -d mesa-$V ] || tar xf mesa_$V.orig.tar.xz
if [ ! -f build/build.ninja ]; then
  meson setup build mesa-$V --prefix="$PREFIX" --libdir=lib -Dbuildtype=release \
    -Dgallium-drivers=panfrost,llvmpipe,zink -Dvulkan-drivers=panfrost -Dplatforms=x11,wayland \
    -Dglx=dri -Degl=enabled -Dgbm=enabled -Dllvm=enabled -Dvideo-codecs= -Dvalgrind=disabled \
    -Dlibunwind=disabled -Dlmsensors=disabled -Dbuild-tests=false ${MESA_EXTRA:-} > build.log 2>&1 \
    || { tail -30 build.log; echo "meson setup failed (full log $W/build.log)"; exit 1; }
fi
nice -n 10 ninja -C build -j "$JOBS" >> build.log 2>&1 || { tail -20 build.log; echo "build failed (log $W/build.log)"; exit 1; }
ninja -C build install >> build.log 2>&1
echo "Mesa $V installed in $PREFIX (system Mesa unchanged). Next: bash $(dirname "$(readlink -f "$0")")/gl-probe/run-gl-probe.sh"
