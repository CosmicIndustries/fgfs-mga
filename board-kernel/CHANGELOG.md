# board-kernel changelog

## 2027-01-02 (patch 0003: the ~/linux GPU clock work on 7.4; plain 5B; security notes)
Mandatory Change Documentation Protocol record. Rollback point: `46f54e7` (this branch before the change). Asked for by the owner. Nothing on the board changed: Desktop Commander was used read-only (no sudo).
- Board audit (read-only): the Dec 31 survey is on the board. It shows a plain ROCK 5B, and `~/linux` (v7.2-rc1 `1e9cdc2ea15a`, not committed) changes 4 kernel files: `drivers/devfreq/devfreq.c`, `drivers/devfreq/governor_userspace.c`, `drivers/gpu/drm/panthor/panthor_devfreq.c`, `include/linux/devfreq.h`. The rest of its diff is a logo SVG and image conversions, which aren't kernel code and aren't ported. The diff was saved read-only as `~/cosmic-kernel-docs/devfreq-panthor-7.2.diff` (sha256 `06eb7b2f...`).
- New `patches-7.4/0003-...patch`: that diff onto v7.4, unchanged (offsets only). 7.4 has nothing like it upstream (`suspend_count` is still an `atomic_t`). panthor's 7.4 probe marks the GPU suspended before devfreq starts and then resumes it, so the start-suspended call keeps the count balanced (read from the source).
- `build-cosmic-7.4.sh` checks after patching that each of the three patches is really in the tree.
- `README.md`: board is a plain 5B, so `DTB=rk3588-rock-5b.dtb`. It also adds a step to remove the Dec 16 7.2 test entry first, a and a GPU clock check on the test boot.
- New `tests/run-devfreq-test.sh` and `tests/devfreq-port-test/`.
- Tests (cloud):
  - 7.4 with 0001-0003: Image, modules and device trees build with no warnings; `devfreq.c` and `governor_userspace.c` clean with `W=1`.
  - `tests/run-devfreq-test.sh` in qemu `virt` (Cortex-A76): 39 of 39 checks pass (deferred update runs at resume, suspend frequency then the pre-suspend one back, nested suspend, failed resume stays suspended and retries, no negative count, userspace governor keeps the pre-suspend speed). The system suspend path (`devfreq_suspend()`/`devfreq_resume()`) isn't exported and wasn't tested.
  - `build-cosmic-7.4.sh` rerun end to end with 0003 (`CROSS_COMPILE` set): 0001 and 0002 seen as applied, 0003 applied, all three patch checks pass, release exactly `7.4.0-cosmic`, Evo Force fallback built. The devfreq test passes on that build too.
  - Not tested: the RK3588 GPU itself, real suspend and resume on the board.
- IP check before push: every changed file checked against the IP Ledger and the user's ideas; nothing from the ledger is in these files (a general Linux devfreq fix).
- Rollback: `git revert` this commit; nothing to undo on the board.

## 2026-12-31 (survey, mainline 7.4 test kernel, installer v3)
Mandatory Change Documentation Protocol record. Rollback point: `0eb993b` (`main` before this branch). Asked for by the owner ("check on updating the kernel and porting our modifications"). Nothing on the board changed; the board was offline.
- New `kernel-survey.sh` (read-only): lists kernels, boot menus, drivers and every kernel source tree in the home folder with commits since its tag and its uncommitted diff, into `~/cosmic-kernel-docs/survey-*`.
- New `patches-7.4/0001-...patch`: Saitek Cyborg Evo Force `06a3:ffb5` in the in-tree `hid-universal-pidff` (mainline has carried that driver since 6.15).
- New `patches-7.4/0002-...patch`: RK3588 gamma LUT write select set with a read-modify-write, so the rest of `LUT_PORT_SEL` is kept (7.4 wrote the whole register). Asked for by the screen-alignment work. 7.4 gives every RK3588 video port `GAMMA_LUT` with 1024 entries and no `CTM` (from the source). Compiles; not tested on a screen.
- New `cosmic-7.4.config`, `build-cosmic-7.4.sh` (no sudo, builds in `~/linux-7.4`, never touches `~/linux`).
- `install-cosmic-kernel.sh` v3 (from the Dec 16 v2 in project files): `DTB=` override; `console=ttyFIQ0` becomes `console=ttyS2` in the new entry for non-BSP kernels.
- `../ffb-driver/patch-evo-cyborg-mainline.py`: cyborg v2 renamed `hid_cyborg_evo_ff` for kernels that ship their own `hid_universal_pidff`.
- Tests (cloud, 4-core x86 with gcc 13 aarch64 cross compiler):
  - Linux 7.4 with the patch and config: Image, modules and device trees build with no warnings; `rk3588-rock-5b-plus.dtb` reads model "Radxa ROCK 5B+"; `hid-universal-pidff.ko` carries the `06A3:FFB5` alias.
  - `build-cosmic-7.4.sh` run end to end (`CROSS_COMPILE` set, fresh home): clone, patch, config checks, build, release exactly `7.4.0-cosmic`, Evo Force fallback `hid_cyborg_evo_ff.ko` built for it.
  - Emulator boot (qemu `virt`, Cortex-A76): the 7.4 kernel boots; `hid-universal-pidff.ko` and `hid_cyborg_evo_ff.ko` both load and register side by side. Not tested: RK3588 hardware, HDMI, NVMe on the board, the stick itself.
  - FFB variants against Radxa BSP 6.1.84-11 (`rockchip_linux_defconfig rk3588_linux.config radxa.config radxa_custom.config`): all 3 compile, 0 C warnings.
  - `ffb-driver/test-source-bootstrap.sh` (now also checks the mainline variant) PASS; `tests/test-installer.sh` 12/12; shellcheck clean.
- IP check before push: every changed file checked against the IP Ledger and the user's ideas: nothing from the ledger is in these files.
- Rollback: `git revert` this commit; nothing to undo on the board.
