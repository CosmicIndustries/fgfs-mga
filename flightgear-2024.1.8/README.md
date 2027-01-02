# FlightGear 2024.1.8 for the ROCK 5B+ (fgfs-mga port, Dec 31 2026)

The fgfs-mga patch stack moved from FlightGear/SimGear 2024.1.7 onto the 2024.1.8 release (out Dec 14 2026).
It builds in its own folders next to the 2024.1.7 build, so the 2024.1.7 build keeps working and stays the
fallback until you point the launcher at 2024.1.8.

## What 2024.1.8 brings (upstream changelog)
- TerraSync downloads of shared scenery objects fixed; slow startup with the DDS texture cache fixed (spurious
  mipmapping); raw glTF files load without an XML wrapper.
- Crash fixes: DrawThreadPerContext threading mode, multiplayer DNS time-out, FGCom radio selection.
- Launcher: language selection, Natural Earth land on the map, a larger-font style; no crash when Qt has no
  network-information backend (fgfs-mga had patched that itself; the upstream fix is now used instead).
- Shader fixes for Intel GPUs and Apple Silicon, better stars, carrier FLOLS halos sized right (FGData).

## Not in this port: the "new renderer"
FlightGear's next branch (no release date) makes the HDR/PBR compositor its only pipeline, removes the ALS
shaders and the Classic pipeline, and requires an OpenGL 4.1 core-profile context. Mesa's Panfrost driver gives the
ROCK 5B+'s Mali-G610 OpenGL 3.1 (and OpenGL ES 3.1, Vulkan 1.4), so next can't run on the board as it stands.
Vulkan/VSG is not in any FlightGear branch. Details: DECISIONS.md, 2026-12-31.

## Files
| File | What |
|---|---|
| `UPSTREAM.txt` | the upstream commits (tags 2024.1.8) and the FGData archive's checksums |
| `prep.sh` | makes `~/builds/simgear-2024.1.8` and `~/builds/flightgear-2024.1.8` (git worktrees of the board's existing `~/builds/simgear` and `~/builds/flightgear`), applies the patches below and commits them on branch `mga-2024.1.8`. Never overwrites an existing tree. |
| `simgear-aeonwave-buffer-once.patch`, `apply-aeonwave-buffer-once.sh` | SimGear's AeonWave sound manager frees each in-memory sound's buffer once (no "aaxBufferDestroy: Invalid or NULL handle" after ATC voices); `prep.sh` applies it to new trees, the script to the existing one, then `bash build.sh sg-aw fg-aw` |
| `simgear-mga-on-2024.1.8.patch`, `simgear-sky-*.patch` | SimGear: sound fixes, sun colour, moon place (unchanged from 2024.1.7, they apply cleanly) |
| `flightgear-mga-on-2024.1.8.patch` + `flightgear-new-files.tgz` | the MGA launcher pages and base changes, rebased on 2024.1.8 |
| `flightgear-sky-*.patch` | sun/moon distance and sky texture path |
| `flightgear-launcher-*.patch`, `flightgear-static-lod-live.patch` | the launcher stages, rebased (carrier search, Demos and Test sound, menu tidy, static-lod live, Career page, menu bar, EnGen sound, add-on de-dupe) |
| `flightgear-launcher-mga-gui.patch` | the bundle: every launcher change from plain 2024.1.8 (made by `make-launcher-bundle.sh`) |
| `apply-launcher-menu.sh` | puts the launcher bundle into the tree, merges hand edits, backs up first (`--check` writes nothing) |
| `build.sh` | builds OpenAL and AeonWave variants into `~/builds/fg-2024.1.8/prefix-*` and the tree's `build*/` folders |
| `flightgear-addon-once.patch`, `apply-addon-once.sh` | the same add-on given twice is loaded once instead of stopping FlightGear ("Unable to register an add-on"); `prep.sh` applies it to new trees, `apply-addon-once.sh` to the existing one |
| `tests/test-stack.sh` | checks the stack against upstream 2024.1.8 (run in CI) |

## Board steps
```
cd ~/builds/fgfs-mga-repo && git pull --ff-only
cd flightgear-2024.1.8
bash prep.sh && bash apply-launcher-menu.sh && bash build.sh
```
`build.sh` prints nothing; follow it with `tail -3 ~/builds/fg-2024.1.8/status` until it says `ALL DONE`. Then this one paste
points the launcher at the new build (backs up `~/.config/fgfs-mga/config`, replaces any old `_NEW` lines, refuses
while the build isn't finished):
```
f=~/.config/fgfs-mga/config; [ -x ~/builds/flightgear-2024.1.8/build/src/Main/fgfs ] || { echo "build not finished yet: tail -3 ~/builds/fg-2024.1.8/status"; false; } && { mkdir -p "${f%/*}"; touch "$f"; cp "$f" "$f.bak-$(date +%Y%m%d-%H%M%S)"; sed -i '/^FGFS_BIN_NEW=/d;/^FGFS_BIN_AEONWAVE_NEW=/d' "$f"; printf '%s\n' 'FGFS_BIN_NEW="$HOME/builds/flightgear-2024.1.8/build/src/Main/fgfs"' 'FGFS_BIN_AEONWAVE_NEW="$HOME/builds/flightgear-2024.1.8/build-aeonwave/src/Main/fgfs"' >> "$f"; grep -n "" "$f"; }
```
Then fly the 2-minute check through `fgfs-mga`. Your FGData 2024.1.7 (`~/.fgfs/fgdata_2024_1`) works with the
2024.1.8 binary: FlightGear only compares the major and minor version (`options.cxx`).

Already built before Dec 31 2026 and FlightGear stops with "Unable to register an add-on ... mga-launcher-extras"? One paste
puts the fix in and rebuilds FlightGear only (`tail -3 ~/builds/fg-2024.1.8/status` until `done fg-aw`):
```
cd ~/builds/fgfs-mga-repo && git pull --ff-only && cd flightgear-2024.1.8 && bash apply-addon-once.sh && bash build.sh fg-openal fg-aw
```

Undo: `sed -i '/^FGFS_BIN_NEW=/d;/^FGFS_BIN_AEONWAVE_NEW=/d' ~/.config/fgfs-mga/config`; the 2024.1.7 build is untouched. The new folders can be removed with
`git -C ~/builds/flightgear worktree remove ~/builds/flightgear-2024.1.8` (and the same for simgear) when you no
longer want them.
