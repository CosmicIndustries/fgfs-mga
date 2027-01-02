# board-kernel decisions

## 2027-01-02
- **Port the ~/linux devfreq work as one patch, unchanged.** It applies to 7.4 with offsets only and 7.4 has no upstream version of it, so I kept it as written on Dec 16 rather than rework it. The emulator test covers the behaviour it promises; the GPU itself is only testable on the board.
- **Remove the 7.2 test entry before adding 7.4.** The installer allows one test entry, and the 7.2 kernel's only kernel change now lives in 0003.
- **`rk3588-rock-5b.dtb`.** The survey shows a plain 5B, not the 5B+ the notes said.

## 2026-12-31
- **Mainline 7.4 as a second boot entry, stock BSP 6.1.84 stays default.** 7.4 is the newest release (Dec 20 2026) and has panthor, the Rocket NPU driver, in-tree `hid-universal-pidff`, and a ROCK 5B+ device tree. The BSP keeps lower idle power, vendor NPU (RKNN, used by `~/cosmic-npu`) and hardware encode, so it stays the fallback. Not 6.18 LTS: older panthor; can be built from the same files if wanted.
- **Radxa BSP 6.1.84-11 not worth chasing now.** Its only change since -9 is camera sensors built in plus Radxa's submodule bump. Our FFB driver compiles against it, so the board can take it through apt whenever Radxa ships it, then rebuild the driver.
- **Evo Force on 7.4: in-tree driver first.** Same device ID and quirk as our `evo-universal` build, so no out-of-tree module is needed. The cyborg v2 build is kept as a fallback under a new module name so the two never load for the same stick.
- **Build on the board, not in the cloud.** Kernel and modules are too big for the repo and publishing binaries is a separate decision; the board script repeats the cloud steps exactly.
- **The Dec 16 7.2 tree (`~/linux`) is not touched.** What it changes is unknown until the survey runs; it gets ported onto 7.4 after that, as its own commits.
- **Gamma LUT write as read-modify-write (0002).** The screen-alignment work named an upstream fix that isn't in 7.4 and that I couldn't find to copy, so 0002 does the same job in the smallest way: only the gamma write-select bits change. If the upstream fix lands, drop 0002 and take theirs.
