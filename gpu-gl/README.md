# OpenGL for FlightGear next's HDR renderer on the Rock 5B+ (Mali-G610)

FlightGear next (the unreleased 2024.2 branch) only has the HDR renderer, and it asks for an OpenGL 4.3 or 4.1 core
context. The board's Panfrost driver reports OpenGL 3.1 because the Mali-G610 has no geometry or tessellation
shaders. Everything here stays out of the system: the system Mesa, kernel and drivers are not touched.

## What was tested (2026-12-31, cloud, Mesa 26.2.8 with Mesa's fake Mali-G610 `drm-shim`)

| Route | Result |
| --- | --- |
| Panfrost as is | GL 3.1, so FlightGear next refuses to start |
| Panfrost with the GL version raised (`MESA_RAISE_GL=1`: 4.3 core + `GL_ARB_compute_shader`) | 4.3 core context made. With the FGData fix below, every HDR program compiles and links through the Mali compiler except the geometry-shader fallback (unused when compute works) and World Scenery 3.0's tessellation |
| Zink (GL on top of PanVK, the Vulkan driver) | GL 2.1 only: PanVK 26.2.8 has no geometryShader, tessellationShader, shaderClipDistance, fillModeNonSolid or multiViewport on the G610 |
| llvmpipe (software GL 4.5) | works everywhere, see `llvmpipe-speed.txt` for the frame rate |
| PCIe graphics card | needs unpublished kernel fixes on the RK3588 (no PCIe cache snooping, 32-bit DMA); costs money; not tried |

Raising the version is a claim, not a feature: the Mali still has no geometry or tessellation hardware. The probe
shows FlightGear next's HDR path doesn't need either. Whether every pass draws correctly can only be seen on the board.

`fgdata-next-hdr-256-invocations.patch` (5 lines): two HDR compute shaders ask for 512 threads per work group;
Panfrost allows 256 (the GLES 3.1 minimum). The patch halves the group (8x8x4, 256x1) and the matching
`workgroup-size` in `Compositor/HDR/hdr.xml`. Both shaders index by global invocation only, so the result is the same.
Small enough to send upstream later (with your yes).

## Board result (2026-12-31, Rock 5B+, kernel 6.1.84-9-rk2410 with panthor, system Mesa 25.0.7)
System Mesa as is: no 4.3 context. System Mesa with GL raised: Mali-G610 (Panfrost) 4.3 core, 65 OK, 8 FAIL, the same
as the cloud: only the geometry fallback and World Scenery 3.0 fail besides the 6 the probe can't assemble. The first
raised run passed the old 120 s limit (cold shader cache); the rerun finished. No newer Mesa is needed for this step.

## Files
| File | What it does |
| --- | --- |
| `gl-probe/run-gl-probe.sh` | 2-minute check, no window: compiles and links all FGData-next shader programs on system Mesa and on the `~/opt` Mesa, plain and raised. Writes only `~/builds/gl-probe/` |
| `build-mesa-prefix.sh` | builds Mesa 26.2.8 (Panfrost, PanVK, Zink, llvmpipe) into `~/opt/mesa-26.2.8`; never uses sudo, prints the apt line if something is missing |
| `mesa-env.sh` | source it to start one program on the `~/opt` Mesa (and `MESA_RAISE_GL=1` for the raised version) |
| `fgdata-next-hdr-256-invocations.patch` | the FGData fix above |

## Board: one paste, about 2 minutes, changes nothing outside ~/builds/gl-probe
```
cd ~/builds/fgfs-mga-repo && git pull --ff-only && bash gpu-gl/gl-probe/run-gl-probe.sh
```
Optional, newer Mesa in its own folder (about an hour on the board):
```
cd ~/builds/fgfs-mga-repo && bash gpu-gl/build-mesa-prefix.sh && bash gpu-gl/gl-probe/run-gl-probe.sh
```
Undo: `rm -r ~/builds/gl-probe` (and `~/opt/mesa-26.2.8 ~/builds/mesa-26.2.8` if you built Mesa).
