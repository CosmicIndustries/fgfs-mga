#!/usr/bin/env bash
# Mock test of install-cosmic-kernel.sh v3 in a fake filesystem (no root, no real /boot).
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; INST="$HERE/../install-cosmic-kernel.sh"
pass=0; fail=0; ok(){ echo "PASS $*"; pass=$((pass+1)); }; bad(){ echo "FAIL $*"; fail=$((fail+1)); tail -25 "$T/out.txt"; }
setup() {
  T="$(mktemp -d)"; M="$T/emmc$T/boot"
  mkdir -p "$T/src/arch/arm64/boot/dts/rockchip" "$T/boot" "$M/extlinux" "$T/bin" "$T/lib/modules" "$T/usr/lib" "$T/efi"
  for f in arch/arm64/boot/Image System.map .config arch/arm64/boot/dts/rockchip/rk3588-rock-5b.dtb arch/arm64/boot/dts/rockchip/rk3588-rock-5b-plus.dtb; do echo "$f" > "$T/src/$f"; done
  printf 'Radxa ROCK 5B\0' > "$T/model"
  cat > "$M/extlinux/extlinux.conf" <<X
default l0
menu title U-Boot menu
timeout 5
label l0
	menu label Debian GNU/Linux 12 (bookworm) 6.1.84-9-rk2410
	linux /boot/vmlinuz-6.1.84-9-rk2410
	initrd /boot/initrd.img-6.1.84-9-rk2410
	fdtdir /usr/lib/linux-image-6.1.84-9-rk2410/
	append root=UUID=2e6a37fe-c35a-4fa1-b3e6-932217ec4dcb console=ttyFIQ0,1500000n8 quiet splash loglevel=4 rw earlycon consoleblank=0 console=tty1 coherent_pool=2M
X
  cp "$M/extlinux/extlinux.conf" "$T/orig.conf"
  cat > "$T/bin/make" <<X
#!/usr/bin/env bash
d=""
for a in "\$@"; do case "\$a" in
  kernelrelease) echo "\${KREL_FAKE:-7.4.0-cosmic}"; exit 0;;
  modules_install) mkdir -p "$T/lib/modules/\${KREL_FAKE:-7.4.0-cosmic}"; exit 0;;
  INSTALL_DTBS_PATH=*) d="\${a#INSTALL_DTBS_PATH=}";;
  dtbs_install) mkdir -p "\$d/rockchip"; cp "$T/src/arch/arm64/boot/dts/rockchip/"*.dtb "\$d/rockchip/"; exit 0;;
esac; done
X
  printf '#!/bin/sh\n[ "$1" = -c ] && echo x > "%s/boot/initrd.img-$3"\nexit 0\n' "$T" > "$T/bin/update-initramfs"
  chmod +x "$T/bin/"*
}
runfake() { env PATH="$T/bin:$PATH" LINUX_SRC="$T/src" LOCALVERSION=-cosmic BOOT="$T/boot" EFI="$T/efi" MODEL_FILE="$T/model" \
  DOCS="$T/docs" SUDO="" MAKE="$T/bin/make" RUNNING=6.1.84-9-rk2410 LIB_MODULES="$T/lib/modules" LIB_IMAGES="$T/usr/lib" \
  MENU_ROOT="$T/emmc" ${DTBX:+DTB=$DTBX} bash "$INST" "$@" > "$T/out.txt" 2>&1; }
conf() { cat "$M/extlinux/extlinux.conf"; }

setup; runfake; rc=$?
[ $rc -eq 0 ] && cmp -s "$T/orig.conf" "$M/extlinux/extlinux.conf" && [ ! -e "$T/boot/vmlinuz-7.4.0-cosmic" ] && ok "check-only changes nothing" || bad "check-only (rc $rc)"

setup; DTBX=rk3588-rock-5b-plus.dtb runfake --install; rc=$?
[ $rc -eq 0 ] || bad "install rc $rc"
[ "$(awk '$1=="default"{print $2}' "$M/extlinux/extlinux.conf")" = l0 ] && ok "default stays l0" || bad "default changed"
conf | grep -q "fdt /usr/lib/linux-image-7.4.0-cosmic/rockchip/rk3588-rock-5b-plus.dtb" && ok "DTB override used in entry" || bad "DTB override"
conf | grep -A8 'label cosmic' | grep append | grep -q 'console=ttyS2,1500000n8' && ok "mainline entry uses ttyS2" || bad "console fix"
conf | grep -A8 'label cosmic' | grep append | grep -q 'ttyFIQ0' && bad "ttyFIQ0 left in mainline entry" || ok "no ttyFIQ0 in mainline entry"
conf | grep -A8 'label cosmic' | grep append | grep -q 'root=/dev/nvme0n1p3' && ok "entry uses root=/dev/nvme0n1p3" || bad "root"
conf | grep -A5 '^label l0' | grep -q ttyFIQ0 && ok "stock entry untouched" || bad "stock entry changed"
[ -s "$M/vmlinuz-7.4.0-cosmic" ] && [ -s "$T/emmc$T/usr/lib/linux-image-7.4.0-cosmic/rockchip/rk3588-rock-5b-plus.dtb" ] && ok "kernel+dtb copied to menu disk" || bad "copies"
RB="$T/docs/rollback-7.4.0-cosmic.sh"; [ -x "$RB" ] && ok "rollback script written" || bad "rollback script"
env PATH="$T/bin:$PATH" bash -c "sed 's/^sudo //' '$RB' > '$T/rb.sh'"; bash "$T/rb.sh" >/dev/null 2>&1
cmp -s "$T/orig.conf" "$M/extlinux/extlinux.conf" && [ ! -e "$M/vmlinuz-7.4.0-cosmic" ] && [ ! -e "$T/lib/modules/7.4.0-cosmic" ] && ok "rollback restores menu and removes files" || { bad "rollback"; diff "$T/orig.conf" "$M/extlinux/extlinux.conf"; }

setup; DTBX=bogus.dtb runfake --install; rc=$?
[ $rc -ne 0 ] && cmp -s "$T/orig.conf" "$M/extlinux/extlinux.conf" && ok "bad DTB refused, nothing changed" || bad "bad DTB (rc $rc)"

setup; KREL_FAKE=6.1.84-11-rk2410 runfake --install; rc=$?
conf | grep -A8 'label cosmic' | grep append | grep -q 'console=ttyFIQ0' && ok "BSP kernel keeps ttyFIQ0" || bad "BSP console"

echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
