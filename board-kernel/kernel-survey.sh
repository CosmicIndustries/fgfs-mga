#!/usr/bin/env bash
# kernel-survey.sh - READ-ONLY inventory of the board's kernels and our kernel changes.
# Changes nothing on the system. Writes only to ~/cosmic-kernel-docs/survey-<time>/ .
# Usage: bash kernel-survey.sh        (no sudo needed; run as your normal user)
set -uo pipefail
TS="$(date +%Y%m%d-%H%M%S)"
OUT="${SURVEY_OUT:-$HOME/cosmic-kernel-docs/survey-$TS}"
HOME_DIR="${SURVEY_HOME:-$HOME}"
mkdir -p "$OUT"
R="$OUT/report.txt"
exec > >(tee "$R") 2>&1
h() { printf '\n===== %s =====\n' "$*"; }
run() { printf '$ %s\n' "$*"; bash -c "$*" 2>&1 | head -n "${LINES_MAX:-60}"; }

h BOARD
run 'tr -d "\0" < /proc/device-tree/model; echo'
run 'tr "\0" " " < /proc/device-tree/compatible; echo'
run 'uname -a'
run 'cat /proc/cmdline'
run 'ls /sys/bus/i2c/devices/ 2>/dev/null | tr "\n" " "; echo'
run 'command -v lspci >/dev/null && lspci -nn'
run 'command -v lsusb >/dev/null && lsusb'
run 'grep -m1 MemTotal /proc/meminfo'
run 'for b in /sys/block/mmcblk*; do [ -e "$b/device/type" ] && echo "$(basename "$b"): $(cat "$b/device/type") $(cat "$b/device/name" 2>/dev/null)"; done'
run 'command ls /dev/ttyUSB* /dev/ttyACM* 2>/dev/null'

h "BOOT MENUS (which kernels can boot)"
for f in /media/radxa/rootfs/boot/extlinux/extlinux.conf /boot/extlinux/extlinux.conf; do
  [ -f "$f" ] && { echo "--- $f"; grep -E '^\s*(default|timeout|label|menu label|linux|fdt|fdtdir|append)' "$f"; }
done
run 'findmnt -no SOURCE,TARGET / /media/radxa/rootfs /boot/efi'
run 'command ls -1 /boot /media/radxa/rootfs/boot 2>/dev/null'
run 'command ls -1 /lib/modules /media/radxa/rootfs/lib/modules 2>/dev/null'
run 'dpkg -l "linux-image-*" "linux-headers-*" 2>/dev/null | grep "^ii"'

h "DRIVERS IN USE"
run 'lsmod | grep -E "panthor|panfrost|mali|bifrost|rknpu|rocket|pidff|universal|r8125|r8169|rtw|8852"'
run 'command ls -l /lib/modules/$(uname -r)/extra /lib/modules/*/extra 2>/dev/null'
run 'cat /etc/modules-load.d/*.conf 2>/dev/null'
run 'grep -h -v "^#" /etc/modprobe.d/*.conf 2>/dev/null | grep . '
run 'command -v glxinfo >/dev/null && glxinfo -B | grep -E "renderer|OpenGL version|core profile"'
run 'dkms status 2>/dev/null'

h "RUNNING KERNEL CONFIG (switches we care about)"
CFG=""
for c in /proc/config.gz "/boot/config-$(uname -r)" "/media/radxa/rootfs/boot/config-$(uname -r)"; do [ -e "$c" ] && { CFG="$c"; break; }; done
echo "config file: ${CFG:-none found}"
if [ -n "$CFG" ]; then
  { case "$CFG" in *.gz) zcat "$CFG";; *) cat "$CFG";; esac; } | grep -E '^(# )?CONFIG_(HID_PID|USB_HID|HID_UNIVERSAL_PIDFF|DRM_PANTHOR|DRM_PANFROST|MALI_BIFROST|ROCKCHIP_RKNPU|PSI|NVME_HWMON|LOCALVERSION|MODVERSIONS)[ =]'
fi

h "KERNEL SOURCE TREES IN HOME (our modifications)"
mapfile -t TREES < <(find "$HOME_DIR" -maxdepth 4 -name MAINTAINERS -path '*inux*' -not -path '*/.cache/*' -printf '%h\n' 2>/dev/null | sort -u)
echo "found ${#TREES[@]} tree(s): ${TREES[*]:-none}"
i=0
for t in "${TREES[@]}"; do
  i=$((i+1)); n="$(basename "$t")-$i"; d="$OUT/trees/$n"; mkdir -p "$d"
  echo "--- tree $i: $t"
  ( cd "$t" || exit
    printf 'version: '; make -s kernelversion 2>/dev/null || head -5 Makefile | tr '\n' ' '; echo
    if git rev-parse --git-dir >/dev/null 2>&1; then
      echo "HEAD: $(git log -1 --format='%H %ad %s' --date=short)"
      echo "branch: $(git rev-parse --abbrev-ref HEAD)  stashes: $(git stash list | wc -l)"
      git log -15 --format='%h %ad %an | %s' --date=short > "$d/last-15-commits.txt"
      echo "describe: $(git describe --tags --always 2>/dev/null)"
      git remote -v | head -4
      base="$(git describe --tags --abbrev=0 2>/dev/null)"
      echo "nearest tag: ${base:-none}"
      if [ -n "$base" ]; then
        echo "commits on top of $base: $(git rev-list --count "$base"..HEAD)"
        git log --no-merges --format='%h %an | %s' "$base"..HEAD | head -200 > "$d/commits-since-tag.txt"
        git diff --stat "$base" HEAD | tail -1
      fi
      git status --short | head -40 > "$d/uncommitted.txt"
      echo "uncommitted files: $(wc -l < "$d/uncommitted.txt") (list in uncommitted.txt)"
      git diff HEAD > "$d/uncommitted.diff"; git diff HEAD --stat | tail -40
      git ls-files --others --exclude-standard | grep -v -E '\.(o|ko|cmd|mod|a)$' | head -100 > "$d/untracked.txt"
    else
      echo "not a git checkout"
    fi
    for c in .config ../out/.config; do [ -f "$c" ] && cp "$c" "$d/dot-config" && break; done
    [ -f include/config/kernel.release ] && echo "built release: $(cat include/config/kernel.release)"
  )
done

h "OTHER KERNEL BITS"
for p in "$HOME_DIR/cosmic-npu" "$HOME_DIR/cosmic-kernel-docs" "$HOME_DIR/builds/saitek-ffb" "$HOME_DIR/builds/fgfs-mga-repo/ffb-driver"; do
  [ -e "$p" ] && { echo "--- $p"; command ls -la "$p" | head -25; }
done

h DONE
echo "Report: $R"
tar -C "$(dirname "$OUT")" -czf "$OUT.tgz" "$(basename "$OUT")" && echo "Bundle: $OUT.tgz ($(du -h "$OUT.tgz" | cut -f1))"
