#!/usr/bin/env bash
# build-cosmic-7.4.sh - build the mainline 7.4 test kernel on the board, in ~/linux-7.4.
# No sudo, installs nothing, never touches ~/linux (the Dec 16 7.2 tree) or /boot.
# Same steps the cloud build used (see CHANGELOG.md). Takes about an hour; FlightGear must be closed.
# Usage: bash build-cosmic-7.4.sh            Next step (needs your OK): see README.md "Install".
set -Eeuo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="${SRC:-$HOME/linux-7.4}"
TAG=v7.4
JOBS="${JOBS:-4}"
LOG="$HOME/cosmic-kernel-docs/build-7.4-$(date +%Y%m%d-%H%M%S).log"
mkdir -p "$(dirname "$LOG")"; exec > >(tee "$LOG") 2>&1
say(){ printf '\n== %s\n' "$*"; }

if pgrep -x fgfs >/dev/null; then echo "FlightGear is running; close it first (the build needs the memory)."; exit 1; fi
avail_mb=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)
free_gb=$(df -Pk "$(dirname "$SRC")" | awk 'NR==2{print int($4/1048576)}')
echo "memory available: ${avail_mb} MB, disk free: ${free_gb} GB, jobs: $JOBS"
[ "$free_gb" -ge 8 ] || { echo "Need at least 8 GB free in $(dirname "$SRC")."; exit 1; }
[ "$avail_mb" -ge 2500 ] || { echo "Less than 2.5 GB memory available; close apps or use JOBS=2."; [ "$JOBS" -le 2 ] || exit 1; }

say "source $SRC at $TAG"
if [ -d "$SRC/.git" ]; then
  [ -z "$(git -C "$SRC" status --porcelain --untracked-files=no)" ] || { echo "$SRC has uncommitted changes; not touching it."; exit 1; }
else
  [ ! -e "$SRC" ] || { echo "$SRC exists and is not a git checkout; move it aside first."; exit 1; }
  git clone --depth 1 --branch "$TAG" https://github.com/torvalds/linux "$SRC"
fi
cd "$SRC"
for p in "$HERE"/patches-7.4/*.patch; do
  subj="$(sed -n 's/^Subject: \[PATCH[^]]*\] //p' "$p" | head -1)"
  if git log --format=%s -20 | grep -qF "$subj"; then echo "already applied: $subj"; continue; fi
  git -c user.name="Cosmic board build" -c user.email=board@localhost am "$p"
done
git log --oneline -4
# each patch really landed
grep -q USB_DEVICE_ID_SAITEK_CYBORG_EVO_FORCE drivers/hid/hid-ids.h || { echo "patch 0001 missing"; exit 1; }
grep -q "regmap_update_bits(vop2->map, RK3568_LUT_PORT_SEL" drivers/gpu/drm/rockchip/rockchip_drm_vop2.c || { echo "patch 0002 missing"; exit 1; }
grep -q "struct mutex suspend_lock;" include/linux/devfreq.h || { echo "patch 0003 missing"; exit 1; }

say "config: arm64 defconfig + cosmic-7.4.config"
make ARCH=arm64 defconfig
scripts/kconfig/merge_config.sh -m .config "$HERE/cosmic-7.4.config"
make ARCH=arm64 olddefconfig
for c in HID_PID HID_UNIVERSAL_PIDFF DRM_PANTHOR DRM_ACCEL_ROCKET; do grep -E "^CONFIG_$c=" .config || { echo "config check failed: $c"; exit 1; }; done

say "build (nice, $JOBS jobs)"
# LOCALVERSION on the command line (not in .config) gives 7.4.0-cosmic with no "+", matching the installer.
nice -n 19 ionice -c3 make ARCH=arm64 LOCALVERSION=-cosmic -j"$JOBS" Image modules dtbs
KREL="$(make -s ARCH=arm64 LOCALVERSION=-cosmic kernelrelease)"
[ "$KREL" = 7.4.0-cosmic ] || { echo "unexpected release $KREL"; exit 1; }
for f in arch/arm64/boot/Image arch/arm64/boot/dts/rockchip/rk3588-rock-5b.dtb arch/arm64/boot/dts/rockchip/rk3588-rock-5b-plus.dtb drivers/hid/hid-universal-pidff.ko drivers/gpu/drm/panthor/panthor.ko; do
  [ -s "$f" ] || { echo "missing build output: $f"; exit 1; }
done
modinfo -F alias drivers/hid/hid-universal-pidff.ko | grep -i 06A3 || { echo "Evo Force id missing from module"; exit 1; }
say "Evo Force out-of-tree fallback (cyborg v2, renamed so it can't clash with the in-tree driver)"
FFB="$HERE/../ffb-driver"; W="$HOME/builds/ffb-$KREL"
if [ -f "$FFB/patch-evo-cyborg-mainline.py" ]; then
  bash "$FFB/bootstrap-driver-sources.sh"
  rm -rf "$W"; mkdir -p "$W"; cd "$W"
  cp -a "$FFB/universal-pidff" "$FFB/cyborg-hid-pidff" "$FFB"/patch-evo*.py .
  for v in evo-universal evo-cyborg; do mkdir -p $v; git -C universal-pidff archive HEAD | tar -x -C $v; done
  python3 patch-evo.py; cp -a evo-cyborg evo-cyborg-v2; python3 patch-evo-cyborg-v2.py; python3 patch-evo-cyborg-mainline.py
  make -C "$SRC" ARCH=arm64 LOCALVERSION=-cosmic M="$W/evo-cyborg-v2-mainline" -j2 modules
  modinfo -F vermagic evo-cyborg-v2-mainline/hid_cyborg_evo_ff.ko
  cd "$SRC"
fi
say "DONE: $KREL built in $SRC (nothing installed)."
echo "Log: $LOG"
