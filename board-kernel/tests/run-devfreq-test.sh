#!/usr/bin/env bash
# Emulator test for patch 0003 (devfreq suspend/resume). Runs in the cloud or
# on any Linux PC with an arm64 cross compiler and qemu; not on the board.
#   KOUT=<built 7.4 output dir> [KSRC=<7.4 source>] bash run-devfreq-test.sh
# KOUT must hold a finished "make Image modules" of 7.4 with patch 0003.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
: "${KOUT:?set KOUT to the built kernel output dir}"
CROSS="${CROSS_COMPILE:-aarch64-linux-gnu-}"
for t in "${CROSS}gcc" qemu-system-aarch64 cpio gzip; do
  command -v "$t" >/dev/null || { echo "missing tool: $t"; exit 1; }
done
[ -s "$KOUT/arch/arm64/boot/Image" ] || { echo "no Image in $KOUT"; exit 1; }
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp "$HERE/devfreq-port-test/devfreq_port_test.c" "$HERE/devfreq-port-test/Kbuild" "$WORK/"
make -s -C "$KOUT" ARCH=arm64 CROSS_COMPILE="$CROSS" M="$WORK" W=1 modules
mkdir -p "$WORK/root/proc" "$WORK/root/sys" "$WORK/root/dev"
"${CROSS}gcc" -static -O2 -o "$WORK/root/init" "$HERE/devfreq-port-test/init.c"
cp "$WORK/devfreq_port_test.ko" "$WORK/root/"
(cd "$WORK/root" && find . | cpio -o -H newc 2>/dev/null | gzip -9 > "$WORK/initrd.gz")
timeout 300 qemu-system-aarch64 -M virt -cpu cortex-a76 -smp 2 -m 1024 -nographic -no-reboot \
  -kernel "$KOUT/arch/arm64/boot/Image" -initrd "$WORK/initrd.gz" \
  -append "console=ttyAMA0 rdinit=/init panic=-1" > "$WORK/boot.log" 2>&1 || true
grep -E 'DFTEST' "$WORK/boot.log" | sed 's/^\[ *[0-9.]*\] //'
if grep -q 'DFTEST RESULT PASS' "$WORK/boot.log" && ! grep -qE 'DFTEST FAIL|Oops|BUG:|WARNING:' "$WORK/boot.log"; then
  echo "devfreq port test: PASS"
else
  echo "devfreq port test: FAIL"; exit 1
fi
