# Board kernel: survey, mainline 7.4 test kernel, install with a way back

For the ROCK 5B (RK3588, Mali-G610). The Dec 31 survey shows a plain 5B, not a 5B+: device tree model "Radxa ROCK 5B", one NVMe, no onboard Wi-Fi. The stock Radxa kernel `6.1.84-9-rk2410`
stays the default boot entry the whole time. Nothing here changes the boot
menu, `/boot`, `/lib/modules` or drivers until you run the install step, and
that step only **adds** one menu entry.

| File | What it does | Needs sudo |
|---|---|---|
| `kernel-survey.sh` | Read-only inventory: board id, boot menus, installed kernels, drivers in use, and every kernel source tree in your home with its commits on top of upstream and its uncommitted diff (this is how "our modifications" in `~/linux` get listed). Writes only `~/cosmic-kernel-docs/survey-*/` and a `.tgz` of it. | no |
| `build-cosmic-7.4.sh` | Clones Linux v7.4 into `~/linux-7.4` (never touches `~/linux`), adds our one kernel patch and config, builds kernel, modules and device trees (about an hour, FlightGear closed), then builds the Evo Force fallback driver for it. Installs nothing. | no |
| `patches-7.4/` | 0001: Saitek Cyborg Evo Force `06a3:ffb5` added to the in-tree `hid-universal-pidff` driver, same ID and quirk as `ffb-driver/patch-evo.py`. 0002: RK3588 gamma LUT updates change only the gamma write-select field of `LUT_PORT_SEL` instead of rewriting the whole register (for the two-screen colour tool). 0003: the Dec 16 `~/linux` GPU clock work, ported unchanged: devfreq holds back frequency changes while the GPU is suspended and applies them at resume, keeps the pre-suspend speed, and panthor starts devfreq suspended to match the GPU. | |
| `cosmic-7.4.config` | Config on top of arm64 `defconfig`: `HID_PID=y` (USB force feedback), `HID_UNIVERSAL_PIDFF=m`, panthor GPU, Rocket NPU, `PSI`, `NVME_HWMON` (both were missing on the BSP kernel, see surgeguard notes), `/proc/config.gz`. | |
| `install-cosmic-kernel.sh` | v3 of the Dec 16 installer. Check-only by default. With `--install` it adds one `cosmic` entry to the boot menu U-Boot really reads, keeps the default, backs up `/boot`, writes a rollback script first. v3 adds `DTB=` (the stock device tree calls the board "ROCK 5B") and uses `console=ttyS2` for non-BSP kernels (mainline has no `ttyFIQ0`). | yes, `--install` only |
| `tests/test-installer.sh` | Mock test of the installer in a fake filesystem (12 checks). | no |
| `tests/run-devfreq-test.sh` | Emulator test of patch 0003: a test module drives suspend, resume, nested calls, a failed resume and the userspace governor on fake devfreq devices (39 checks). Cloud or PC with qemu, not the board. | no |

## Order

1. Survey (read-only): `bash board-kernel/kernel-survey.sh`
2. Build (no sudo): `bash board-kernel/build-cosmic-7.4.sh`
3. Remove the Dec 16 7.2 test entry first, only after you say yes (the installer refuses while a `cosmic` entry is in the menu; 0003 carries that kernel's GPU clock work, so nothing is lost): `bash ~/cosmic-kernel-docs/rollback-7.2.0-rc1-cosmic-panthor-v7-g1e9cdc2ea15a-dirty.sh`
4. Check the install (read-only): `LINUX_SRC=~/linux-7.4 LOCALVERSION=-cosmic DTB=rk3588-rock-5b.dtb bash board-kernel/install-cosmic-kernel.sh`
   The board is a plain 5B, so `rk3588-rock-5b.dtb`. The 5B+ tree can leave the NVMe unseen, and then the test boot stops before login (power-cycle, and the default boots).
   Install, only after you say yes: same line with `--install`.
5. Test boot: pick `Cosmic 7.4.0-cosmic TEST` at the U-Boot menu. That menu shows on the serial console (UART2, header pins 6/8/10, 1500000 baud).
   Checks on the test boot: `uname -r` says `7.4.0-cosmic`; both screens up; `xrandr --output HDMI-2 --brightness 0.7` darkens HDMI-2 evenly with no tint and HDMI-1 stays on (the stock kernel turns it green); `xrandr --output HDMI-2 --brightness 1`; `fgfs-mga ffb show`; `cat /sys/class/devfreq/fb000000.gpu/cur_freq` rises while FlightGear runs and falls after it closes (GPU clock, patch 0003); a 2-minute FlightGear check.
6. Undo: `bash ~/cosmic-kernel-docs/rollback-7.4.0-cosmic.sh` (see ROLLBACK.md).

Do not run `u-boot-update` while the test entry is in the menu.
