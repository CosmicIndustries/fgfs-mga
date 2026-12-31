#!/usr/bin/env bash
# install-cosmic-kernel.sh  (v3, 2026-12-31: DTB= override, mainline console fix)
# Installs a self-built kernel on the ROCK 5B as an EXTRA boot entry, in the
# boot menu U-Boot actually reads. It never removes or replaces any other
# kernel and never changes the default boot entry.
#
# Usage (run it as a file, do not paste it into the shell):
#   bash install-cosmic-kernel.sh                      # check only, changes nothing
#   bash install-cosmic-kernel.sh --install            # check, then install
#   add --replace-test-kernel to first remove an earlier copy of THIS SAME
#   test kernel (same version string only; nothing else is touched).
#   For the mainline 7.4 test kernel:
#   LINUX_SRC=~/linux-7.4 LOCALVERSION=-cosmic DTB=rk3588-rock-5b-plus.dtb bash install-cosmic-kernel.sh
#   DTB= overrides the device tree picked from the running model (the stock DT says
#   "ROCK 5B" even on a 5B+). A mainline kernel has no ttyFIQ0, so console=ttyFIQ0
#   is turned into console=ttyS2 in the new entry only.
#
# Logs and docs: $DOCS (default ~/cosmic-kernel-docs): CHANGELOG.md,
# SYSTEM_STATE.md, DECISIONS.md, ROLLBACK.md, a full log, and a rollback script.

set -euo pipefail

# ---------- settings (overridable for testing) ----------
LINUX_SRC="${LINUX_SRC:-$HOME/linux}"
LOCALVERSION="${LOCALVERSION:--cosmic-panthor-v7}"
BOOT="${BOOT:-/boot}"                 # /boot on the running root (NVMe)
EFI="${EFI:-/boot/efi}"
MODEL_FILE="${MODEL_FILE:-/proc/device-tree/model}"
DOCS="${DOCS:-$HOME/cosmic-kernel-docs}"
ROOT_DEV="${ROOT_DEV:-/dev/nvme0n1p3}"
SUDO="${SUDO-sudo}"
MAKE="${MAKE:-make}"
RUNNING="${RUNNING:-$(uname -r)}"
LIB_MODULES="${LIB_MODULES:-/lib/modules}"
LIB_IMAGES="${LIB_IMAGES:-/usr/lib}"
MENU_ROOT="${MENU_ROOT-auto}"         # filesystem root that holds the boot menu U-Boot reads

MODE=check
REPLACE=0
for a in "$@"; do
  case "$a" in
    --install) MODE=install ;;
    --replace-test-kernel) REPLACE=1 ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "Unknown option: $a" >&2; exit 2 ;;
  esac
done

TS="$(date +%Y%m%d-%H%M%S)"
PROBLEMS=()
say()  { printf '%s\n' "$*"; }
hdr()  { printf '\n========== %s ==========\n' "$*"; }
problem() { PROBLEMS+=("$*"); say "PROBLEM: $*"; }
warn()    { say "WARNING: $*"; }
lists_running() { [ -f "$1" ] && grep -Eq "^[[:space:]]*linux[[:space:]]+/boot/vmlinuz-${RUNNING//./\\.}[[:space:]]*$" "$1"; }

# ---------- 1. preflight (read-only) ----------
hdr "BOARD"
MODEL="$(tr -d '\0' < "$MODEL_FILE" 2>/dev/null || true)"
say "Model (from the running device tree): ${MODEL:-unknown}"
DTB_GIVEN="${DTB:-}"
case "$MODEL" in
  *"5B+"*|*"5B Plus"*|*"5B plus"*|*"5B-Plus"*) DTB=rk3588-rock-5b-plus.dtb ;;
  *"ROCK 5B"*|*"Rock 5B"*|*"ROCK5B"*)          DTB=rk3588-rock-5b.dtb ;;
  *) DTB=""; problem "Board model not recognised as ROCK 5B or 5B+; refusing to guess a device tree." ;;
esac
if [ -n "$DTB_GIVEN" ]; then
  case "$DTB_GIVEN" in rk3588-rock-5b.dtb|rk3588-rock-5b-plus.dtb) ;; *) problem "DTB=$DTB_GIVEN is not a ROCK 5B or 5B+ device tree." ;; esac
  [ "$DTB_GIVEN" = "$DTB" ] || warn "Using DTB=$DTB_GIVEN, not $DTB that the running model suggests."
  DTB="$DTB_GIVEN"
  say "Device tree to use: rockchip/$DTB (given)"
else
  [ -n "$DTB" ] && say "Device tree to use: rockchip/$DTB (matches what boots now)"
fi

hdr "BUILD"
if [ -n "${KREL:-}" ]; then
  say "Kernel release (given): $KREL"
else
  KREL="$($MAKE -s -C "$LINUX_SRC" ARCH=arm64 kernelrelease LOCALVERSION="$LOCALVERSION")"
  say "Kernel release: $KREL"
fi
for f in arch/arm64/boot/Image System.map .config; do
  if [ -s "$LINUX_SRC/$f" ]; then say "found $f"; else problem "Missing build output: $LINUX_SRC/$f"; fi
done
if [ -n "$DTB" ] && [ ! -s "$LINUX_SRC/arch/arm64/boot/dts/rockchip/$DTB" ]; then
  problem "Missing device tree: arch/arm64/boot/dts/rockchip/$DTB (run: make ARCH=arm64 dtbs)"
fi
case "$KREL" in *-dirty) warn "Source tree has uncommitted changes; the diff will be saved in $DOCS." ;; esac

hdr "WHICH BOOT MENU IS IN USE"
say "Running kernel: $RUNNING"
if [ "$MENU_ROOT" = auto ]; then
  MENU_ROOT=""
  CANDIDATES=("")
  if command -v findmnt >/dev/null 2>&1; then
    while IFS= read -r m; do [ "$m" = / ] || CANDIDATES+=("$m"); done < <(findmnt -rn -t ext4 -o TARGET 2>/dev/null)
  fi
  [ -n "${EXTRA_ROOTS:-}" ] && for m in $EXTRA_ROOTS; do CANDIDATES+=("$m"); done
  FOUND=()
  for c in "${CANDIDATES[@]}"; do
    f="${c}${BOOT}/extlinux/extlinux.conf"; [ -z "$c" ] && f="$BOOT/extlinux/extlinux.conf"
    if lists_running "$f"; then FOUND+=("${c:-/}"); say "Running kernel is listed in: $f"; fi
  done
  case "${#FOUND[@]}" in
    0) problem "No mounted boot menu lists the running kernel ($RUNNING). Files on $EFI:"
       find "$EFI" -maxdepth 3 -type f 2>/dev/null | head -20 || true ;;
    1) [ "${FOUND[0]}" = / ] || MENU_ROOT="${FOUND[0]}" ;;
    *) problem "More than one boot menu lists the running kernel: ${FOUND[*]}. Not guessing." ;;
  esac
fi
MBOOT="${MENU_ROOT}${BOOT}"; [ -z "$MENU_ROOT" ] && MBOOT="$BOOT"
MLIB="${MENU_ROOT}${LIB_IMAGES}"; [ -z "$MENU_ROOT" ] && MLIB="$LIB_IMAGES"
EXTLINUX="$MBOOT/extlinux/extlinux.conf"
DEFAULT_LABEL=""
if [ -f "$EXTLINUX" ]; then
  DEFAULT_LABEL="$(awk '$1=="default"{print $2; exit}' "$EXTLINUX")"
  say "Boot menu in use: $EXTLINUX (default label: ${DEFAULT_LABEL:-none})"
fi

hdr "EARLIER COPIES OF THIS TEST KERNEL"
EXISTING=()
for p in "$BOOT/vmlinuz-$KREL" "$BOOT/initrd.img-$KREL" "$BOOT/System.map-$KREL" "$BOOT/config-$KREL" \
         "$LIB_MODULES/$KREL" "$LIB_IMAGES/linux-image-$KREL" \
         "$MBOOT/vmlinuz-$KREL" "$MBOOT/initrd.img-$KREL" "$MLIB/linux-image-$KREL"; do
  [ -e "$p" ] && EXISTING+=("$p")
done
if [ "${#EXISTING[@]}" -gt 0 ]; then
  say "Found (from an earlier install attempt):"; printf '  %s\n' "${EXISTING[@]}" | sort -u
  [ "$REPLACE" -eq 1 ] || problem "An earlier copy of $KREL exists. Add --replace-test-kernel to remove just those files first."
else
  say "None."
fi
for f in "$BOOT/extlinux/extlinux.conf" "$EXTLINUX"; do
  if [ -f "$f" ] && grep -q "cosmic" "$f"; then
    problem "$f already has a 'cosmic' entry. Remove it (or run the rollback script) first."
  fi
done

hdr "DISKS"
if command -v lsblk >/dev/null 2>&1; then
  DUPS="$(lsblk -rno UUID,PATH 2>/dev/null | awk 'NF==2{c[$1]++; p[$1]=p[$1]" "$2} END{for(u in c) if(c[u]>1) print u":"p[u]}')"
  if [ -n "$DUPS" ]; then
    warn "Filesystems sharing a UUID (root=UUID= is ambiguous):"; say "$DUPS"; say "The new entry uses root=$ROOT_DEV."
  fi
fi
for d in "$BOOT" "$MBOOT"; do
  FREE_MB="$(df -Pm "$d" 2>/dev/null | awk 'NR==2{print $4}')"
  say "Free space on $d: ${FREE_MB:-?} MB"
  if [ -n "${FREE_MB:-}" ] && [ "$FREE_MB" -lt 300 ]; then problem "Less than 300 MB free on $d."; fi
done

hdr "RESULT"
if [ "${#PROBLEMS[@]}" -gt 0 ]; then
  say "Stopped. Nothing was changed. Problems:"
  for p in "${PROBLEMS[@]}"; do say " - $p"; done
  exit 3
fi
if [ "$MODE" = check ]; then
  say "All checks passed. Nothing was changed."
  NEXT="bash $0 --install"; [ "${#EXISTING[@]}" -gt 0 ] && NEXT="$NEXT --replace-test-kernel"
  say "Next: $NEXT"
  exit 0
fi

# ---------- 2. install ----------
mkdir -p "$DOCS"
LOG="$DOCS/install-$KREL-$TS.log"
BACKUP="$DOCS/backup-$TS"
mkdir -p "$BACKUP"
run() { printf '%s  $ %s\n' "$(date -Is)" "$*" | tee -a "$LOG"; "$@" 2>&1 | tee -a "$LOG"; }

hdr "BACKUP"
run cp -a "$EXTLINUX" "$BACKUP/extlinux.conf.in-use"
if [ -f "$BOOT/extlinux/extlinux.conf" ] && [ "$BOOT/extlinux/extlinux.conf" != "$EXTLINUX" ]; then
  run cp -a "$BOOT/extlinux/extlinux.conf" "$BACKUP/extlinux.conf.nvme"
fi
run $SUDO tar --one-file-system -czf "$BACKUP/boot-in-use.tar.gz" -C "$(dirname "$MBOOT")" "$(basename "$MBOOT")"
if git -C "$LINUX_SRC" rev-parse HEAD >/dev/null 2>&1; then
  git -C "$LINUX_SRC" rev-parse HEAD > "$BACKUP/source-commit.txt"
  git -C "$LINUX_SRC" diff HEAD > "$BACKUP/source-diff.patch"
fi

# rollback script is written before any change
RB="$DOCS/rollback-$KREL.sh"
cat > "$RB" <<EOF
#!/usr/bin/env bash
# Removes test kernel $KREL. Does not touch any other kernel or the default entry.
set -u
sudo sed -i '/^# BEGIN cosmic-$KREL/,/^# END cosmic-$KREL/d' "$EXTLINUX"
sudo update-initramfs -d -k "$KREL" 2>/dev/null || true
sudo rm -f "$BOOT/vmlinuz-$KREL" "$BOOT/initrd.img-$KREL" "$BOOT/System.map-$KREL" "$BOOT/config-$KREL"
sudo rm -f "$MBOOT/vmlinuz-$KREL" "$MBOOT/initrd.img-$KREL"
sudo rm -rf "$LIB_MODULES/$KREL" "$LIB_IMAGES/linux-image-$KREL" "$MLIB/linux-image-$KREL"
echo "Removed $KREL. Default boot entry: \$(awk '\$1=="default"{print \$2; exit}' "$EXTLINUX")"
# Last resort, restore the in-use /boot: sudo tar -xzf "$BACKUP/boot-in-use.tar.gz" -C "$(dirname "$MBOOT")"
EOF
chmod +x "$RB"

if [ "$REPLACE" -eq 1 ] && [ "${#EXISTING[@]}" -gt 0 ]; then
  hdr "REMOVE EARLIER COPY OF $KREL ONLY"
  run bash "$RB"
fi

hdr "INSTALL ON THE RUNNING ROOT"
run $SUDO $MAKE -C "$LINUX_SRC" ARCH=arm64 LOCALVERSION="$LOCALVERSION" INSTALL_MOD_STRIP=1 \
    INSTALL_MOD_PATH="${INSTALL_MOD_PATH:-}" modules_install
run $SUDO install -D -m 0644 "$LINUX_SRC/arch/arm64/boot/Image" "$BOOT/vmlinuz-$KREL"
run $SUDO install -D -m 0644 "$LINUX_SRC/System.map" "$BOOT/System.map-$KREL"
run $SUDO install -D -m 0644 "$LINUX_SRC/.config"    "$BOOT/config-$KREL"
run $SUDO $MAKE -C "$LINUX_SRC" ARCH=arm64 LOCALVERSION="$LOCALVERSION" \
    INSTALL_DTBS_PATH="$LIB_IMAGES/linux-image-$KREL" dtbs_install
[ -s "$LIB_IMAGES/linux-image-$KREL/rockchip/$DTB" ] || { say "Device tree not installed; stopping. Run: bash $RB"; exit 4; }
run $SUDO update-initramfs -c -k "$KREL"
[ -s "$BOOT/initrd.img-$KREL" ] || { say "initramfs not created; stopping. Run: bash $RB"; exit 4; }

if [ "$MBOOT" != "$BOOT" ]; then
  hdr "COPY KERNEL, INITRAMFS AND DEVICE TREES TO THE BOOT PARTITION U-BOOT READS"
  run $SUDO install -D -m 0644 "$BOOT/vmlinuz-$KREL"    "$MBOOT/vmlinuz-$KREL"
  run $SUDO install -D -m 0644 "$BOOT/initrd.img-$KREL" "$MBOOT/initrd.img-$KREL"
  run $SUDO mkdir -p "$MLIB"
  run $SUDO cp -a "$LIB_IMAGES/linux-image-$KREL" "$MLIB/"
  run sync
  cmp -s "$BOOT/vmlinuz-$KREL" "$MBOOT/vmlinuz-$KREL" || { say "Kernel copy does not match; stopping. Run: bash $RB"; exit 4; }
  cmp -s "$BOOT/initrd.img-$KREL" "$MBOOT/initrd.img-$KREL" || { say "initramfs copy does not match; stopping. Run: bash $RB"; exit 4; }
  [ -s "$MLIB/linux-image-$KREL/rockchip/$DTB" ] || { say "Device tree copy missing; stopping. Run: bash $RB"; exit 4; }
fi

hdr "ADD BOOT ENTRY (default unchanged)"
APPEND="$(awk -v L="$DEFAULT_LABEL" '
  $1=="label"{inl=($2==L)} inl && $1=="append"{ $1=""; sub(/^ /,""); print; exit }' "$EXTLINUX")"
APPEND="$(printf '%s' "$APPEND" | sed -E 's/(^| )root=[^ ]+//g; s/(^| )single( |$)/ /g; s/^ +//')"
[ -n "$APPEND" ] || APPEND="console=ttyFIQ0,1500000n8 rw earlycon consoleblank=0 console=tty1 coherent_pool=2M"
case "$KREL" in
  6.1.*-rk*) ;;                                   # Rockchip BSP kernels have the FIQ debugger console
  *) APPEND="$(printf '%s' "$APPEND" | sed -E 's/console=ttyFIQ0,/console=ttyS2,/g')" ;;
esac
ENTRY="$(cat <<EOF
# BEGIN cosmic-$KREL (added $TS by install-cosmic-kernel.sh; u-boot-update will remove it)
label cosmic
	menu label Cosmic $KREL TEST
	linux /boot/vmlinuz-$KREL
	initrd /boot/initrd.img-$KREL
	fdt /usr/lib/linux-image-$KREL/rockchip/$DTB
	append root=$ROOT_DEV $APPEND
# END cosmic-$KREL
EOF
)"
printf '%s\n' "$ENTRY" | $SUDO tee -a "$EXTLINUX" >/dev/null
printf '%s  appended to %s:\n%s\n' "$(date -Is)" "$EXTLINUX" "$ENTRY" >> "$LOG"
NEW_DEFAULT="$(awk '$1=="default"{print $2; exit}' "$EXTLINUX")"
if [ "$NEW_DEFAULT" != "$DEFAULT_LABEL" ]; then
  say "Default label changed unexpectedly; restoring backup."
  $SUDO cp -a "$BACKUP/extlinux.conf.in-use" "$EXTLINUX"; exit 5
fi
sync

# ---------- 3. docs ----------
{
  printf '\n## %s — installed %s as test boot entry\n' "$TS" "$KREL"
  printf -- '- Boot menu changed: %s (appended label cosmic; default stays %s)\n' "$EXTLINUX" "$DEFAULT_LABEL"
  printf -- '- Added on running root: %s/{vmlinuz,initrd.img,System.map,config}-%s, %s/%s, %s/linux-image-%s\n' "$BOOT" "$KREL" "$LIB_MODULES" "$KREL" "$LIB_IMAGES" "$KREL"
  if [ "$MBOOT" != "$BOOT" ]; then
    printf -- '- Copied to boot partition: %s/{vmlinuz,initrd.img}-%s, %s/linux-image-%s\n' "$MBOOT" "$KREL" "$MLIB" "$KREL"
  fi
  printf -- '- Backup: %s ; log: %s ; rollback: %s\n' "$BACKUP" "$LOG" "$RB"
} >> "$DOCS/CHANGELOG.md"
{
  printf '\n## %s\n- Running kernel: %s\n- Boot menu U-Boot reads: %s (default %s)\n' "$TS" "$RUNNING" "$EXTLINUX" "$DEFAULT_LABEL"
  printf -- '- Test entry: cosmic -> %s, fdt %s, root=%s\n' "$KREL" "$DTB" "$ROOT_DEV"
} >> "$DOCS/SYSTEM_STATE.md"
{
  printf '\n## %s\n- Entry goes in the menu that lists the running kernel (%s), found by searching mounted ext4 roots.\n' "$TS" "$EXTLINUX"
  printf -- '- Device tree %s, chosen from the running device tree model.\n' "$DTB"
  printf -- '- root=%s, because eMMC and NVMe rootfs share a UUID.\n' "$ROOT_DEV"
  printf -- '- Broadcom Wi-Fi overlay left out for the first test; modules stripped.\n'
} >> "$DOCS/DECISIONS.md"
{
  printf '\n## %s — %s\n1. If it will not boot: power-cycle and let it boot the default (%s).\n' "$TS" "$KREL" "$DEFAULT_LABEL"
  printf '2. Remove the test kernel: bash %s\n3. Last resort: sudo tar -xzf %s/boot-in-use.tar.gz -C %s\n' "$RB" "$BACKUP" "$(dirname "$MBOOT")"
} >> "$DOCS/ROLLBACK.md"
if command -v git >/dev/null 2>&1; then
  git -C "$DOCS" rev-parse >/dev/null 2>&1 || git -C "$DOCS" init -q
  printf 'backup-*/*.tar.gz\n' > "$DOCS/.gitignore"
  git -C "$DOCS" add -A >/dev/null 2>&1 && git -C "$DOCS" commit -qm "Install $KREL as test boot entry" >/dev/null 2>&1 || true
fi

hdr "DONE"
say "Installed $KREL as boot entry 'cosmic' in $EXTLINUX. Default is still '$DEFAULT_LABEL'."
say "Next: reboot and pick 'Cosmic $KREL TEST' at the U-Boot menu."
say "If it fails, power-cycle and let it boot the default. To remove it: bash $RB"
say "Do not run u-boot-update during the test; it would remove the entry."
say "Docs: $DOCS"
