# board-kernel changelog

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
