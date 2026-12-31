# board-kernel system state

## 2026-12-31 (from notes; board offline, not re-read)
- Running: Radxa BSP `6.1.84-9-rk2410`, panthor, Mesa 25.0.7 (bookworm-backports). U-Boot reads the menu on `mmcblk1p3` (`/media/radxa/rootfs/boot/extlinux/extlinux.conf`, default `l0`); root resolves to NVMe `nvme0n1p3` (both share UUID `2e6a37fe`). Device tree model says "Radxa ROCK 5B".
- Also on the board: `~/linux` 7.2.0-rc1-cosmic-panthor-v7 (Dec 16, uncommitted changes), its test files on NVMe `/boot` with no menu entry; packages `6.1.84-8-rk2410-pidff`; headers `6.1.84-18-rk2410-nocsf`; Evo Force driver built for 6.1.84-9 (Dec 26).
- Upstream: Linux 7.4 (Dec 20), 7.3.11 stable, 6.18 LTS; Radxa BSP 6.1.84-11 (Dec 30).
- HDMI note for mainline: the Feb 2026 "Rock 5B black HDMI at 1080p60" regression was fixed for its reporter by the hdptx "Clock fixes" series; 7.4's driver has that series' changes (no `restrict_rate_change`, uses `FIELD_PREP_WM16`). Read from the source, not tested on a screen.
