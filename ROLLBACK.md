# Rollback

Pick the point to return to, then either revert (keeps history, safe on a shared `main`) or check out a branch at that point.

| Point | Commit | What it is |
|---|---|---|
| Before the Quaternius deer and coyote (mga-wildlife 1.3.1) | `e88258b` | `main`; undo with `git revert <commit>` (brings back 1.3.0's home-made deer and coyote) |
| Before deer, coyotes, frogs and real fences (mga-wildlife 1.3.0, fgfs-mga 1.11.1) | `e02bfe8` | `main`; undo with `git revert 9231820`, or fly with `--no-fences` and the ground-animal slider at 0 |
| Before the two private aircraft folders were taken off `main` | `87f48b83` | `main` with `aircraft/skymaster-uvj` and `aircraft/cosmic-ag-docking-addons`; `git revert <commit>` brings them back, and makes them public again |
| Before the Board Update skipped what is already in place (mga-ambient 0.3.3) | `bcc22ab` | `main` that re-fetched turned-down recordings and re-made every fleet DDS each Update; undo with `git revert <commit>` |
| Before fgfs-mga memcheck (fgfs-mga 1.11.2) | `6d98469` | `main` without the memory tool; undo with `git revert <commit>` |
| Before ambient hiss gate and Listen to (mga-ambient 0.3.2) | `e02bfe8` | `main` at mga-ambient 0.3.1; undo with `git revert <commit>`, then Board Update cuts the 0.3.1 way |
| Before ambient wind low cut, quieter cabin rain and the guarded refresh (mga-ambient 0.3.1) | `1a49bd3` | `main` at mga-ambient 0.3.0; undo with `git revert <commit>`, then Board Update cuts the 0.3.0 way |
| Before distant dogs and voices on the wind (mga-ambient 0.3.0) | `f0d551d` | `main` without the event layers; undo with `git revert <commit>` |
| Before ambient loops that never repeat and the spectrogram pass (mga-ambient 0.2.0) | `408e408` | `main` with two or three clips per layer in a random order; undo with `git revert <commit>`, then Board Update cuts the old way |
| Before the red nose (mga-seasons 1.1.0) | `0bf898c` | `main` with no red nose; undo with `git revert <commit>`, or Seasons > Red nose on / off |
| Before the ambient step shows progress | `4db1ca4` | `main` whose step 5b printed nothing until it finished; undo with `git revert <commit>` |
| Before bug drop jobs (mga-career 0.6.0) | `5379c69` | `main` with no sterile insect release jobs; undo with `git revert <commit>` |
| Before ag jobs on real crop prices (mga-career 0.5.0) | `736887d` | `main` with no ag jobs in career mode; undo with `git revert <commit>` |
| Before the In-game Revenue Service (mga-career 0.4.0) | `cb9ef87` | `main` with no taxes in career mode; undo with `git revert <commit>` |
| Before your photos on the house wall (mga-career 0.3.1) | `b67f9ff` | `main` whose house was a closed box; undo with `git revert <commit>` |
| Before ambient sound (mga-ambient 0.1.0, fgfs-mga 1.11.0) | `5be5739` | `main` without the ambient sound add-on; undo with `git revert <commit>`, then on the board `bash install.sh --undo` and remove `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-ambient/Sounds` and `~/.cache/fgfs-mga/ambient-recordings` |
| Before career photos in the logbook and the test career (mga-career 0.3.0, fgfs-mga 1.10.7) | `fa322e1` | `main` with no photo album and no `--career-test`; undo with `git revert <commit>` |
| Before radar returns inside a volume and the live METAR check (mga-wxradar 1.2.0, fgfs-mga 1.10.6) | `99d73f5` | `main` whose radar drew Advanced Weather's volumes as boxes; then `bash install.sh` and Board window > Update to rebuild the sky overlay |
| Before the Bigfoot swaps on a clock change (mga-career 0.2.3) | `f29c4e1` | `main` that picked the model only at the start of a hunt; undo with `git revert <commit>` |
| Before creepy Bigfoot on Halloween only (mga-career 0.2.2) | `233fa1f` | `main` with creepy on any 3 AM or rare night; undo with `git revert <commit>`, or set `creepy-halloween-only=0` |
| Before the creepy Bigfoot Easter egg (mga-career 0.2.1) | `b1ebac5` | `main` with the friendly Bigfoot only; undo with `git revert <commit>`, or set `creepy-at-3am=0` and `creepy-night-chance=0` |
| Before wildlife 1.2.2 (test flock measured as drawn) | `14c7fda` | `main`; undo with `git revert <commit>` |
| Before wildlife 1.2.1 (nearest bird, test flock, 550 m) | `0453d93` | `main` before the second commit on branch `wildlife-r3`; undo with `git revert <commit>` |
| Before wildlife round 3 (eye-scale, weather in the Wildlife window, mga-wildlife 1.2.0) | `57a9abb` | `main` before branch `wildlife-r3`; undo with `git revert <commit>` |
| Before the E6B FROM SIM fix (mga-efb 1.1.1) | `75f7224` | `main` whose FROM SIM gave TAS 0 on the ground; then reinstall with `bash install.sh` |
| Before random objects off under OSM buildings (fgfs-mga 1.10.5) | `7bacc10` | `main` with FlightGear's random apartment blocks |
| Before tree marks and the tall-building report (fgfs-mga 1.10.4) | `b863b46` | `main` that used Microsoft's estimate under trees |
| Before single-return lidar roofs (fgfs-mga 1.10.3) | `5e5e100` | `main` that read pine tops as roofs |
| Before Red Griffin's aircraft type per fleet plane (fgfs-mga 1.10.2) | `29a3735` | `main`; Red Griffin's type can then be set by hand in its Settings |
| Before the 15 km building area and FAA zip fix (fgfs-mga 1.10.1) | `9e61ba8` | `main` that built the whole 3 x 3 degrees and lost the FAA file |
| Before lidar heights and live sources (fgfs-mga 1.10.0) | `b035952` | `main` without lidar; then `fgfs-mga-buildings remove-lidar` (or `rm -rf ~/.local/share/fgfs-mga/lidar-venv`) to take the reader off the board |
| Before the building download fix (fgfs-mga 1.9.1) | `0077af2` | `main` with the dead Georgia link and endless retries |
| Before Eastman buildings from public records (fgfs-mga 1.9.0) | `6726503` | `main` before `fgfs-mga-buildings`; or delete `~/.fgfs/fgfs-mga-scenery/Buildings` |
| Before the Seminole belly fix (fleet detail) | `cdd5e0d` | `main` before the Seneca normal map was taken off and its wear kept off stretched and shared texture areas |
| Before OSM 3D scenery (fgfs-mga 1.8.0) | `cb81e4e` | `main` before the OSM layers were switched on; or set `OSM_LAYERS=off` in the config |
| Before wildlife round 2 (small birds, mga-wildlife 1.1.0) | `a72e0e7` | `main` before branch `wildlife-r2`; undo with `git revert <commit>` (add-on files, `board-checks.json` wildlife rev 2) |
| Before lessons per plane, live-weather radar and the E6B | `82c8340` | `main` before branch `fleet-lessons-radar-e6b` (mga-lessons 0.2.0, mga-fdlas 0.2.0, mga-wxradar 1.1.0, mga-efb 1.1.0, fleet specs) |
| Before the menu bar clean-up (mga-menu) | `0077af2` | `main` before branch `menu-bar`; undo with `git revert -m 1 <merge>`, or drop `mga-menu` from ADDONS to keep the old menus |
| Before the Board window hid passed checks | `b073aab` | `main` before branch `board-hide-passed`; undo with `git revert -m 1 <merge>` |
| Before board checks round 3 (Cabri light on the skids, satellite haze) | `bf5e8e2` | `main` before branch `cabri-light-skids`; undo with `git revert -m 1 <merge>` |
| Before fleet detail map types (AO, gloss, glow) | `e058aab` | `main` before the occlusion, gloss and light maps and `fleet-detail` check rev 2 |
| Before the KEZM ramp start fix (fgfs-mga 1.7.1) | `6bc1b8d` | `main` before the own airport data was put first in every scenery list |
| Before the wildlife add-on | `83dabba` | `main` before `mga-wildlife` (branch `wildlife-in-sim`) |
| Before fleet detail (fgfs-mga 1.7.0) | `e1e5564` | `main` with board checks round 2, KEZM scenery and career mode, before worn fleet textures and `--detail` |
| Before board checks round 2 | `d120117` | `main` before the satellite dot fix, the Board window's fly-through-tool and reopen, and the Cabri weight limit |
| Before the Bigfoot fix (mga-career 0.1.1) | `e5c4198` | `main` with mga-career 0.1.0 |
| Before career mode | `aee06df` | `main` before `mga-career`, `--career`/`--bigfoot` and the `career-bigfoot` check |
| Before the board check fixes | `dba2c47` | `main` with the Board window, before the Cosmic-G500 folder copy, the G1000 publisher fallback, satellite tips and the reworked checks |
| Before the scenery round (KEZM airport data) | `d120117` | `main` with the Board window and its fixes, before `world/airports` and `--ramp` |
| Before the Board window (fgfs-mga 1.6.0) | `9538290` | `main` after the 2026-12-17 merge, before `fgfs-mga board` |
| Before the 2026-12-17 merge of PRs #17 to #24 | `c7ea0cb` | `main` with the cloud test bench, before FDLAS, sound fixes, strict jet tests, checklists and logbook, avionics, fleet round 4, sky round 2 and training lessons |
| Before the FDLAS add-on (branch `fdlas-phase1`) | `20e08ae` | Docs-files commit on `main` |
| Before the strict jet criteria | `82f0353` | `main` before PR #19 (`test/strict-jet-criteria`); reverting PR #19's merge restores the old jet checks |
| Before checklists and student logbook | parent of the `checklists-logbook` merge (or close the draft PR) | Removes the seven written checklists, run-time tie pruning, `mga-logbook`, `--pilot` and `fgfs-mga logbook` |
| Before the docs files | parent of the commit that added this file | Documentation only; removing it changes no code |
| Before fleet round 4 | `c7ea0cb` | `main` after the cloud test bench, before liveries, Cabri G2 and launcher 1.4.1 |
| Before the 2026-12-17 cloud test bench | `82f0353` | `main` before `tests/bench/` and `bench-checks.yml` |
| Before the 2026-12-17 sound round | `82f0353` | `main` with Launcher 1.4.0, before the AeonWave NEON/signal fixes and the Arrow horn |
| Before the 2026-12-17 avionics round | `c7ea0cb` | `main` before the Seminole NXi, radar, flight bag and Panel Studio 0.5.23 (branch `avionics-round`) |
| Before the training lessons | `c7ea0cb` | `main` before `mga-lessons` and fgfs-mga 1.5.0 |
| Before Panel Trainer on its own | `0d46bf8` | `training-lessons` before `--page` and `fgfs-mga trainer`; revert that one commit to drop only this |
| Before the ILS lesson | `285fa80` | `training-lessons` before `warrior-ils-kmcn` and the approach lesson type; revert that one commit to drop only this |
| Before the 2026-12-17 launcher round | `20e08ae` | `main` before Panel Studio and the launcher sound test / Demos patch |
| End of 2026-12-13 work | `603ec5f` | `main` before 2026-12-16 |
| Before the 2026-12-13 PR merges | `1739d38` | 2026-12-12 merge |
| 2026-12-10 checkpoint | `e21dff0` | Carrier respawn fix |

## Undo the wildlife add-on
- In the repo: `git revert <commit>` (the commit "Wildlife in the sim: mga-wildlife add-on ..."), then `bash launcher/build.sh`.
- On the board without a revert: Wildlife > Wildlife settings > untick Wildlife on, or take `mga-wildlife` out of the `ADDONS=` line in `~/.config/fgfs-mga/config`. Remove the files with `rm -r ~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-wildlife`. Nothing else on the board is changed by it.

## Undo fleet detail (fgfs-mga 1.7.0)
- Code: `git revert -m 1 <merge of fleet-detail>` on `main` (or reset to `e1e5564` on a branch).
- On the board: `bash aircraft/fleet-detail/install-fleet-detail.sh --undo` (run it once per install to step back), or just fly with `--no-detail`; deleting `~/.fgfs/Aircraft/{PA28,SenecaII,R22}/Models/Detail/` and the `*-detail.xml` files also removes it. Stock aircraft files were never changed.
## Undo the scenery round (KEZM airport data)
- In the repo: `git revert` the two commits "KEZM ground network, ramp starts and real tower/ground radios" and "Board check for the KEZM ramp start", then `bash launcher/build.sh`; or go back to `d120117`.
- On the board: delete `~/.fgfs/fgfs-mga-scenery` (or `bash install.sh --undo`); fgfs-mga then leaves it out and FlightGear goes back to fgdata's KEZM (it rebuilds its navigation cache once).

## Undo the board check fixes
- Code: `git revert -m 1 <merge of board-checks-fix>` on `main`.
- On the board: the Board update kept `~/.fgfs/Aircraft/PA28/Models/Cosmic-G500.bak-YYYYMMDD`; to go back, move the folder back over `Cosmic-G500`. Check results for the four reworked checks are kept by rev, so the old results come back with the old file.

## Undo career mode
- In the repo: `git revert <commit>` (the commit "Career mode and the Bigfoot photo hunt"), then `bash launcher/build.sh`.
- On the board, without a revert: take `mga-career` out of the `ADDONS` line in `~/.config/fgfs-mga/config` (or `fgfs-mga --addons "..."` without it), and delete `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-career/`. Your career is only in `~/.fgfs/Export/mga-career/`; delete that folder to start over.
- Only the 2026-12-24 Blender Bigfoot (mga-career 0.2.0): `git revert <commit>` ("Realistic friendly Bigfoot built in Blender"), or reset to `2d1dacf`; then Update in the Board window. Without a revert: `--prop:/sim/mga-career/bigfoot/model=box` brings back the box figure. The 0.1.2 files are also in `/mnt/project-files/fg-career/backup-bigfoot-0.1.2-0453d93/`.
- Only the 2026-12-23 Bigfoot fix (mga-career 0.1.2): `git revert <commit>` ("Bigfoot beside the runway, brown"), or reset to `aef9eb9`; then Update in the Board window.

## Undo the Board window (fgfs-mga 1.6.0)
- In the repo: `git revert <commit>` (the commit "fgfs-mga 1.6.0: Board window"), then `bash launcher/build.sh`.
- On the board: `bash install.sh --undo` puts back the launcher and tools the last install replaced; the menu entry's backup is in that install's `desktop/` folder. What an Update did: `git -C ~/builds/fgfs-mga-repo switch -c before-update <undo point it printed>`, the `.bak-YYYYMMDD` copies next to `SenecaII`, `glass.nas` and the config, and each aircraft installer's `--undo`. Check results: `fgfs-mga board reset` (keeps a `.bak` of the results).

## Undo the 2026-12-17 merge of PRs #17 to #24
- One PR only: `git revert -m 1 <merge commit>` (find it with `git log --merges --oneline c7ea0cb..main`; each is named "Merge branch '<branch>' into main"), then `bash launcher/build.sh` if it touched `launcher/`, commit, and on the board pull and rerun `bash install.sh`. Reverting #20 or #21/#22 also needs the merge fix `98e7a65` reverted, or the checklist test fails.
- All of it: `git revert -m 1 <newest merge>` and so on back to the first, or `git revert --no-commit c7ea0cb..main` then one commit. A reset to `c7ea0cb` and force-push rewrites shared history and needs the owner's explicit OK.
- On the board: `bash install.sh --undo` puts back what the last install replaced; `bash aircraft/cabri-g2/install-cabri.sh --undo`, `bash aircraft/liveries/install-mga-liveries.sh --undo` and `bash aircraft/real-sounds/install.sh --undo` undo those installers.

## Undo a single merged PR
The PRs were squash-merged, so each is one commit:
```
git revert <commit>   # #12 5b2ed52, #13 dbc44c9, #14 bc5e8eb
```

## Undo the 2026-12-17 launcher round
- Launcher sound test and Demos patch (one commit): `git revert <commit>` (the commit after the Panel Studio merge).
- Panel Studio merge: `git revert -m 1 <merge commit>` (keeps the branch history; `panel-studio/` is removed from `main`).
- On the board: reinstall the older launcher with `bash launcher/install-fgfs-mga.sh --undo` (one undo step per install). If the FlightGear patch was applied, `patch -R -p1 < flightgear-2024.1.7/flightgear-launcher-demos-sound-test.patch` in the source tree and rebuild.

## Undo the 2026-12-17 cloud test bench
One commit adds `tests/bench/`, `.github/workflows/bench-checks.yml` and these doc entries: `git revert <commit>`. Nothing on the board uses it. To remove a bench from a cloud machine, delete `~/fgbench` (or the `BENCH` folder); apt packages it installed stay.
## Undo the 2026-12-17 sound round
- In the repo: `git revert <commit>` of the sound-round commit (one commit).
- Board libaax: `aeonwave-fixed-build.sh` now saves the library it replaces as `libaax.so.4.0.0.before-<time>` in `~/builds/aeonwave-fixed-prefix/lib/aarch64-linux-gnu/`; copy that back over `libaax.so.4.0.0` to undo. The previous build tree is kept as `~/builds/aeonwave-fixed.backup.*/original`. Plain `fgfs-mga` (OpenAL build) does not use libaax at all.
- Arrow horn: `bash aircraft/real-sounds/install.sh --undo` restores the Arrow's previous sound setup.

## Undo the 2026-12-17 avionics round
- Not merged: close draft PR and leave `main` as it is. If merged: `git revert -m 1 <merge commit>`.
- On the board: delete `~/.fgfs/Aircraft/SenecaII/PA44-180-nxi-set.xml`, `Models/PA44-180-nxi.xml`, `Models/Cosmic-G500/gdu2-seminole.xml` and `Models/Cosmic-TwinEIS/`; put back the older `glass.nas` copies if wanted (`git show c7ea0cb:aircraft/fleet-round/built/SenecaII/Models/Cosmic-G500/glass.nas`); remove `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-wxradar` and `mga-efb`, or take them out of `ADDONS`; reinstall the launcher from `c7ea0cb` (`bash launcher/install-fgfs-mga.sh`).
- Panel Studio: `git checkout c7ea0cb -- panel-studio` returns 0.5.22.

## Undo fleet round 4
- In git: `git revert <merge or squash commit of the fleet-round4 PR>` (or don't merge the PR).
- On the board: `bash aircraft/cabri-g2/install-cabri.sh --undo` and `bash aircraft/liveries/install-mga-liveries.sh --undo` (each restores its last backup or removes its own files; stock aircraft files were never touched). Launcher: `bash launcher/install-fgfs-mga.sh --undo`. For one flight without the new graphics: `fgfs-mga --aa 0 --no-shadows --no-trees`.

## Undo the 2026-12-17 sky round 2
One commit (branch `sky-round2`): `git revert <commit>`. On the board, without reverting: fly with `--no-satellites` (satellites) or `--no-sky` (whole overlay, globe included), or set `SATELLITES=""` in the config. Reinstalling the older launcher (`bash launcher/install-fgfs-mga.sh --undo`) and rerunning `make-sky-overlay.py` from the older checkout puts the overlay back as it was. Cached elements: `~/.cache/fgfs-mga/tle-*.txt`, `~/.fgfs/Export/mga-satellites.txt` (safe to delete).
NOAA winds aloft (same branch, own commit): `git revert <commit>`, or without reverting fly with `--no-winds-aloft` or set `WINDS_ALOFT=""`; in a flight, setting `/environment/mga-winds/enabled` to false puts FlightGear's own aloft table back. Cached bulletins: `~/.cache/fgfs-mga/windtemp-*.txt`, `~/.fgfs/Export/mga-winds-aloft.txt` (safe to delete).

## Undo the training lessons
- Unmerged: close the draft PR; nothing on `main` changes.
- Merged: `git revert <commit>` (or `-m 1 <merge commit>`). On the board, `bash launcher/install-fgfs-mga.sh --undo` puts the 1.4.0 launcher back, and `rm -r ~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-lessons` removes the add-on. A config with its own `ADDONS` line that names `mga-lessons` only gets a "skipping add-on" warning once it's gone. Lesson results in `~/.fgfs/Export/mga-lessons/` are yours and are left alone.

## Look at an older state without changing `main`
```
git switch -c rollback-check <commit>
```

## Return `main` to an older state
Prefer `git revert <commit>..HEAD` over a reset. A reset plus force-push rewrites shared history and needs an explicit OK.

## FDLAS add-on (branch `fdlas-phase1`)
Before merge: delete the branch. After a merge: `git revert <merge commit>`, then `bash launcher/build.sh`.
On the board, without reverting: drop `mga-fdlas` from `ADDONS` in `~/.config/fgfs-mga/config` (or run `fgfs-mga --addons "..."` without it), or remove `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-fdlas/`; `bash install.sh --undo` also removes the files the last install created. Recordings in `~/.fgfs/Export/fdlas/` are left alone.
## Undo the checklists and student logbook on the board
After `bash install.sh` from the `checklists-logbook` branch:
```
bash install.sh --undo   # puts back the files that install replaced; files it created
                         # (the mga-logbook add-on, the new checklists) move into the backup folder
```
Your Logbook data (`~/.fgfs/Export/Addons/org.flightgear.addons.logbook/logbook.sqlite`) is never written by these changes. Flights logged with `--pilot` keep that name in their Callsign column.

## Undo lessons per plane, live-weather radar and the E6B (2026-12-23)
- Revert the merge on `main` (`git revert -m 1 <merge commit>`), or check out `82c8340`'s copies of `launcher/addons/mga-lessons`, `mga-fdlas`, `mga-wxradar`, `mga-efb`, `launcher/board-checks.json` and `launcher/addons/tests`, and delete `launcher/fleet-specs/`.
- On the board: Board window > Update after the revert puts the old add-ons back in `~/.fgfs/FlightGear-2024.1-Addons-MGA/`. Lesson results and FDLAS recordings already written stay; they are only data.
- Radar only: Radar menu > Show the instructor's cells gives the old behaviour without any revert.
