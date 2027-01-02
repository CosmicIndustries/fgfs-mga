# Rollback

Pick the point to return to, then either revert (keeps history, safe on a shared `main`) or check out a branch at that point.

| Point | Commit | What it is |
|---|---|---|
| 2027-01-02 Board guided session (`fgfs-mga board session`), carrier checks added | `e6cb5ea` | `git revert` the commit, then Board Update; `rm ~/.local/share/fgfs-mga/board-session.json ~/.local/share/fgfs-mga/board-updated.json` |
| 2027-01-02 KEZM real taxiways, ramps, lines and signs on the ground (fgfs-mga 1.17.0) | `ce548b6` | `git revert` the commit, Board Update, then `python3 ~/.local/share/fgfs-mga/airports/pavement_overlay.py remove KEZM --out ~/.fgfs/fgfs-mga-scenery` |
| 2027-01-02 B-17 engines: turbos, governed feathering props, levers, the real start (aircraft/b17-engines 1.0.0) | `9ae43fe` | `git revert --no-edit 9ae43fe..5673a8f` (the three B-17 engine commits), then on the board `python3 -I ~/builds/fgfs-mga-repo/aircraft/b17-engines/patch_b17.py undo` (puts the six stock B-17 files back from `~/cosmic-fleet/backups`) |
| 2027-01-01 KEZM COM2 on Ground, AWOS on standby (ATC that wouldn't stop, fgfs-mga 1.16.5) | `df60ebe` | `git revert` the commit, then Board Update |
| 2027-01-01 Warrior EL wire along the glareshield (warrior-cockpit 1.3.1) | `7a8a65f` | `git revert` the commit, then Board Update |
| 2027-01-01 Warrior daylight panel, cabin lights, underglow, parked starts off the runway (warrior-cockpit 1.3.0) | `63127e5` | `git revert` the commit, then Board Update |
| 2027-01-01 B-17 oxygen system (add-on mga-oxygen 1.0.0, launcher 1.16.4) | `9e2c273` | `git revert` the commit, then Board Update; `rm -r ~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-oxygen` |
| 2027-01-01 Plane-specific checklists for the whole fleet (mga-checklist data) | `84a6d2a` | `git revert` the commit, then Board Update |
| 2027-01-01 Lidar trees always on, KEZM taxiway names per FAA diagram (fgfs-mga 1.16.3) | `950b76e` | `git revert` the commit, then Board Update |
| 2027-01-01 Military TAFs in the Weather Studio, TAF turbulence in the sim (MGA Studio 0.7.1, launcher 1.16.2) | `9486fff` | `git revert` the commit, then `bash install.sh` to rebuild the sky overlay without `mga-taf.nas`; or untick "Fly a TAF's turbulence layers" |
| 2027-01-01 mga-tower-hours 1.1.0 (one call to the open tower) | `10b95b6` | `git revert` the commit, then `bash install.sh` on the board |
| 2026-12-31 KEZM tower hours (mga-tower-hours, launcher 1.16.1) | `914c51d` | `git revert` the commit, then `bash install.sh` on the board |
| 2026-12-31 KEZM without Atlanta Approach rows (Red Griffin tower clears landings) | `8993e06` | `git revert` the commit, then `bash install.sh` on the board |
| 2026-12-31 AeonWave buffer freed once (SimGear 2024.1.8) | `af53f52` | `git revert` the commit; board: `git -C ~/builds/simgear-2024.1.8 apply -R ~/builds/fgfs-mga-repo/flightgear-2024.1.8/simgear-aeonwave-buffer-once.patch`, then `bash build.sh sg-aw fg-aw` |
| 2027-01-01 Warrior tie-downs only on the ramp, damage message once (warrior-cockpit 1.2.0) | `c203ab6` | `git revert` the commit, then Board Update |
| 2027-01-01 Warrior gear breaks past its certified limit (warrior-cockpit 1.1.0) | `f4a3b01` | `git revert` the commit, then Board Update; stock PA28: `python3 -I ~/builds/fgfs-mga-repo/aircraft/warrior-cockpit/patch_warrior.py undo` |
| 2026-12-31 Warrior cockpit and walkaround items | `46de8be` | `git revert` the commit; board: `python3 -I ~/builds/fgfs-mga-repo/aircraft/warrior-cockpit/patch_warrior.py undo` |
| 2026-12-31 AeonWave in-memory sound rate fix (slow ATC voices) | `9b975ff` | `git revert` the commit; board (FlightGear closed): copy the newest `~/builds/aeonwave-fixed-prefix/lib/aarch64-linux-gnu/libaax.so.4.0.0.before-<time>` back over `libaax.so.4.0.0` |
| Before the menus-after-reset fix | `af53f521` | `main` before branch `menu-after-reset`; undo with `git revert -m 1 <merge>` |
| Before the menu check log lines | `0eb993ba` | `main` before branch `menu-log-lines`; undo with `git revert -m 1 <merge>` |
| 2026-12-31 FlightGear next build and `fgfs-mga --next` (launcher 1.16.0) | `b556126` | `git revert` the commit, then `bash install.sh` on the board; `rm -r ~/builds/fg-next` |
| 2026-12-31 add-on given twice loads once (2024.1.8) | `fac8bb7` | `git revert` the commit; board: `git -C ~/builds/flightgear-2024.1.8 apply -R ~/builds/fgfs-mga-repo/flightgear-2024.1.8/flightgear-addon-once.patch`, then `bash build.sh fg-openal fg-aw` |
| 2026-12-31 `gpu-gl/` (OpenGL probe, Mesa prefix) | `bc0bd6b` | `git revert` the commit; board: `rm -r ~/builds/gl-probe ~/opt/mesa-26.2.8 ~/builds/mesa-26.2.8` (only what exists) |
| Before the FlightGear 2024.1.8 port and the add-on de-dupe stage | `f52da68` | `main`; undo with `git revert <commit>`. On the board: take the two `FGFS_BIN_*_NEW` lines out of `~/.config/fgfs-mga/config` to fly 2024.1.7 again; `git -C ~/builds/flightgear worktree remove ~/builds/flightgear-2024.1.8` (and simgear) removes the new trees; `~/builds/fg-2024.1.8/` holds its build and backups |
| Before the Engine sound EnGen choice in the launcher | `a7c092a` | `main`; undo with `git revert <commit>`; after a board rebuild, the launcher backup folder's `restore.sh` from that rebuild puts the files back, then `build.sh fg-openal fg-aw` |
| Before MGA Studio 0.6.0 (Weather, Model, Hangar, Demo, Sound tabs; fgfs-mga 1.15.0) | `d69ade0` | `main`; undo with `git revert <commit>`; then remove `~/.local/bin/mga-studio` and `~/.config/fgfs-mga/launcher-tools.d/mga-studio.json`; `STUDIO_WX=0` in `~/.config/fgfs-mga/config` turns the weather plan off without a revert |
| Before the launcher menu bar, artwork and the merging apply script | `8b473bb` | `main`; undo with `git revert <commit>`; in the FlightGear tree run the newest `~/builds/fg-2024.1.7/launcher-backups/<time>/restore.sh`, then `build.sh fg-openal fg-aw` |
| Before Career page round 2 and the gui FlightGear choice (fgfs-mga 1.14.2) | `6c7eb54` | `main`; undo with `git revert <commit>`; `FGFS_GUI_BIN=/usr/local/bin/fgfs` in `~/.config/fgfs-mga/config` brings back the old launcher window without a revert |
| Before the launcher Career page (fgfs-mga 1.14.1) | `ee4a63d` | `main`; undo with `git revert <commit>`; after a board rebuild, `git -C ~/builds/flightgear-2024.1.7 apply -R` the career-page patch and run `build.sh fg-openal fg-aw` |
| Before the launcher menu tidy-up, launcher translations and the static-lod live patch | `a6ee377` | `main`; undo with `git revert <commit>`; after a board rebuild, `git -C ~/builds/flightgear-2024.1.7 apply -R` the static-lod, menu-tidy and Demos patches (in that order) and run `build.sh fg-openal fg-aw` |
| Before the next-gen jets' cockpit muffling fix | `16e3d25` | `main`; undo with `git revert <commit>`, then Board window > Update |
| Before the Arrow EnGen installer and `fgfs-mga --engen` (1.13.6) | `b8828ce` | `main`; undo with `git revert <commit>`; on the board `bash ~/builds/fgfs-mga-repo/engen/fg/install-engen-arrow.sh --undo` removes the added files |
| Before the sound-fade fix and EnGen's FlightGear pack | `8d9fa6a` | `main`; undo with `git revert <commit>`, then Board window > Update writes the old sound files back |
| Before moving aircraft backups out of ~/.fgfs/Aircraft | `915604c` | `main`; undo with `git revert <commit>`; moved backups are in `~/cosmic-fleet/backups` |
| Before career missions in order and the career launcher (fgfs-mga 1.14.0, mga-career 0.8.0) | `564949d` | `main`; undo with `git revert <commit>`, or `--prop:/sim/mga-career/all-open=true` to open every mission |
| Before the fish passage survey (mga-career 0.7.0) | `7f8cce3` | `main`; undo with `git revert <commit>` |
| Before the PR #41 CI fixes (path-injection guard, FIFO hang) | `606c37b` | `claude/cosmic-ufo-wub-wub`; undo with `git revert <commit>` |
| Before the Cosmic UFO's wub-wub easter egg (sound, hull pulse, force feedback) | `8d9fa6a` | `main`; undo with `git revert <commit>` |
| Before Santa's plane pulled by reindeer (mga-wildlife 1.8.0) | `30d04e4` | `main`; undo with `git revert <commit>` |
| Before the FFB driver build override (FFB_KERNEL_BUILD) | `a69b498` | `main`; undo with `git revert <commit>` |
| Before stronger force feedback and the softer twist rudder (fgfs-mga 1.13.5) | `cc9bff1` | `main`; undo with `git revert <commit>`, or `fgfs-mga ffb set master=70 spring=45 buffet=50 rumble=35` and `fgfs-mga controls shape rudder deadzone=0.04 expo=0 smooth=0` |
| Before Georgia songbird colour swaps (mga-wildlife 1.7.0) | `8d9fa6a` | `main`; undo with `git revert <commit>` |
| Before the Dec 25 history scrub (one changelog sentence) | private bundle `fg-career/backups/fgfs-mga-before-scrub-2026-12-25.bundle`, old `main` `26706ab` | restoring it republishes the sentence; only with the user's word |
| Before the building ground fix (missed fgelev heights) | `71a056f` | `main`; undo with `git revert <commit>` |
| Before the fence ground fix (missed fgelev heights) | `3b18090` | `main`; undo with `git revert <commit>` |
| Before Board Update installed the Cosmic UFO (East Beach) | `9b46706` | `main` where the UFO's files exist in the repo but Board Update never copies them anywhere; undo with `git revert <commit>` |
| Before the Cosmic UFO (East Beach) camera craft | `5006634` | `main` with no `aircraft/cosmic-ufo-east-beach/`; undo with `git revert <commit>`, or just delete that directory - nothing else references it |
| Before dolphins and whales at sea (mga-wildlife 1.6.0) | `9293b80` | `main`; undo with `git revert <commit>` (or `/sim/mga-wildlife/sea-density` at 0) |
| Before launch hooks (fgfs-mga 1.13.4) | `213742e` | `main`; undo with `git revert <commit>` |
| Before in-air starts with the engine running (fgfs-mga 1.13.3, mga-airstart) | `aeb9a56` | `main`; undo with `git revert <commit>` (or `--prop:/sim/mga-airstart/enabled=0`) |
| Before the fence-file read fix (fgfs-mga 1.13.2) | `6de6df2` | `main` where FlightGear refused mga-wildlife's fence file; undo with `git revert <commit>` |
| Before lidar trees drawn and old-model pruning (fgfs-mga 1.13.1) | `1addde1` | `main`; undo with `git revert <commit>` |
| Before the campus roof photo (fgfs-mga 1.13.0) | `75017e0` | `main`; undo with `git revert <commit>` |
| Before eastern cottontails and the Easter eggs (mga-wildlife 1.5.0) | `fd9ef1a` | `main`; undo with `git revert <commit>` (or the ground-animal slider at 0) |
| Before the campus remake stamp (fgfs-mga 1.12.2) | `8a3f116` | `main`; undo with `git revert <commit>` |
| Before the campus axis fix (fgfs-mga 1.12.1) | `f259a50` | `main` with the campus model on its side; undo with `git revert <commit>` |
| Before Eastman's vultures, wild turkeys and feral hogs (mga-wildlife 1.4.0) | `00018d1` | `main`; undo with `git revert <commit>` (or the Wildlife sliders at 0) |
| Before holiday moon settings and the moon fix (mga-seasons 1.3.0) | `757371a` | `main`; undo with `git revert <commit>`; a board already rebuilt with the moon fix keeps it until its trees are rebuilt from the old patches |
| Before real trees and the MGA campus from the lidar (fgfs-mga 1.12.0) | `6370927` | `main` without lidar trees or site models; on the board also remove `~/.fgfs/fgfs-mga-scenery/Trees` and the campus model and its marked STG lines in `Objects` |
| Before the military jets round (modulated burner, SR-72 scramjet, F-22 turbulence) | `5006634` | `main`; undo with `git revert <commit>`, then Board window > Update puts the old jets back |
| Before holiday moons (mga-seasons 1.2.0) | `e92339d` | `main`; undo with `git revert <commit>`, or switch off with Seasons > Holiday moon on / off |

| Before the Quaternius deer and coyote (mga-wildlife 1.3.1) | `0e9c10f` | `main`; undo with `git revert <commit>` (brings back 1.3.0's home-made deer and coyote) |
| Before deer, coyotes, frogs and real fences (mga-wildlife 1.3.0, fgfs-mga 1.11.1) | `ae3e61a` | `main`; undo with `git revert 8171fd4`, or fly with `--no-fences` and the ground-animal slider at 0 |
| Before the history scrub (all branches) | private bundle `fg-career/backups/fgfs-mga-before-history-scrub-2026-12-24.bundle`, old `main` `e795c0f` | restoring it republishes the IP; only with the user's word |
| Before the two private aircraft folders were taken off `main` | `5ddd808a` | `main` with `aircraft/skymaster-uvj` and `aircraft/cosmic-ag-docking-addons`; history was scrubbed, so these folders are no longer in this repository (the private repo has them) |
| Before engine sound files and failed downloads were checked | `15ec237` | `main` that rewrote engine sound files and retried failed recordings every Update; undo with `git revert <commit>` |
| Before bird-song chips were turned down (mga-ambient 0.3.6) | `691e642` | `main` at mga-ambient 0.3.5; undo with `git revert <commit>` |
| Before event clips passed over clinks (mga-ambient 0.3.5) | `0b2dce1` | `main` at mga-ambient 0.3.4; undo with `git revert <commit>` |
| Before the ambient Level slider went to +30 dB and was kept (mga-ambient 0.3.4) | `18d54c5` | `main` with the slider at -20..+10 dB, reset each flight; undo with `git revert <commit>` |
| Before the Warrior's stock wind and avionics fan were tidied | `5006634` | `main` where the stock PA28 wind played at 0 kt and the avionics fan at engine-like level; undo with `git revert <commit>` and on the board `bash aircraft/real-sounds/install.sh --undo` |
| Before the Board Update skipped what is already in place (mga-ambient 0.3.3) | `965aacf` | `main` that re-fetched turned-down recordings and re-made every fleet DDS each Update; undo with `git revert <commit>` |
| Before fgfs-mga memcheck (fgfs-mga 1.11.2) | `915e956` | `main` without the memory tool; undo with `git revert <commit>` |
| Before ambient hiss gate and Listen to (mga-ambient 0.3.2) | `ae3e61a` | `main` at mga-ambient 0.3.1; undo with `git revert <commit>`, then Board Update cuts the 0.3.1 way |
| Before ambient wind low cut, quieter cabin rain and the guarded refresh (mga-ambient 0.3.1) | `a2a66cb` | `main` at mga-ambient 0.3.0; undo with `git revert <commit>`, then Board Update cuts the 0.3.0 way |
| Before distant dogs and voices on the wind (mga-ambient 0.3.0) | `06defad` | `main` without the event layers; undo with `git revert <commit>` |
| Before ambient loops that never repeat and the spectrogram pass (mga-ambient 0.2.0) | `4d9ff06` | `main` with two or three clips per layer in a random order; undo with `git revert <commit>`, then Board Update cuts the old way |
| Before the red nose (mga-seasons 1.1.0) | `0395e5d` | `main` with no red nose; undo with `git revert <commit>`, or Seasons > Red nose on / off |
| Before the ambient step shows progress | `86a91f7` | `main` whose step 5b printed nothing until it finished; undo with `git revert <commit>` |
| Before bug drop jobs (mga-career 0.6.0) | `a241bf1` | `main` with no sterile insect release jobs; undo with `git revert <commit>` |
| Before ag jobs on real crop prices (mga-career 0.5.0) | `1453236` | `main` with no ag jobs in career mode; undo with `git revert <commit>` |
| Before the In-game Revenue Service (mga-career 0.4.0) | `b05608d` | `main` with no taxes in career mode; undo with `git revert <commit>` |
| Before your photos on the house wall (mga-career 0.3.1) | `28a6acb` | `main` whose house was a closed box; undo with `git revert <commit>` |
| Before ambient sound (mga-ambient 0.1.0, fgfs-mga 1.11.0) | `0d4b00d` | `main` without the ambient sound add-on; undo with `git revert <commit>`, then on the board `bash install.sh --undo` and remove `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-ambient/Sounds` and `~/.cache/fgfs-mga/ambient-recordings` |
| Before career photos in the logbook and the test career (mga-career 0.3.0, fgfs-mga 1.10.7) | `c529887` | `main` with no photo album and no `--career-test`; undo with `git revert <commit>` |
| Before radar returns inside a volume and the live METAR check (mga-wxradar 1.2.0, fgfs-mga 1.10.6) | `0637b58` | `main` whose radar drew Advanced Weather's volumes as boxes; then `bash install.sh` and Board window > Update to rebuild the sky overlay |
| Before the Bigfoot swaps on a clock change (mga-career 0.2.3) | `c8a19fc` | `main` that picked the model only at the start of a hunt; undo with `git revert <commit>` |
| Before creepy Bigfoot on Halloween only (mga-career 0.2.2) | `256419c` | `main` with creepy on any 3 AM or rare night; undo with `git revert <commit>`, or set `creepy-halloween-only=0` |
| Before the creepy Bigfoot Easter egg (mga-career 0.2.1) | `bae6489` | `main` with the friendly Bigfoot only; undo with `git revert <commit>`, or set `creepy-at-3am=0` and `creepy-night-chance=0` |
| Before wildlife 1.2.2 (test flock measured as drawn) | `1011a03` | `main`; undo with `git revert <commit>` |
| Before wildlife 1.2.1 (nearest bird, test flock, 550 m) | `8dd5ad6` | `main` before the second commit on branch `wildlife-r3`; undo with `git revert <commit>` |
| Before wildlife round 3 (eye-scale, weather in the Wildlife window, mga-wildlife 1.2.0) | `2eaf4b3` | `main` before branch `wildlife-r3`; undo with `git revert <commit>` |
| Before the E6B FROM SIM fix (mga-efb 1.1.1) | `5b3036f` | `main` whose FROM SIM gave TAS 0 on the ground; then reinstall with `bash install.sh` |
| Before random objects off under OSM buildings (fgfs-mga 1.10.5) | `d7d2034` | `main` with FlightGear's random apartment blocks |
| Before tree marks and the tall-building report (fgfs-mga 1.10.4) | `0db69f7` | `main` that used Microsoft's estimate under trees |
| Before single-return lidar roofs (fgfs-mga 1.10.3) | `df7d9d2` | `main` that read pine tops as roofs |
| Before Red Griffin's aircraft type per fleet plane (fgfs-mga 1.10.2) | `36cca5d` | `main`; Red Griffin's type can then be set by hand in its Settings |
| Before the 15 km building area and FAA zip fix (fgfs-mga 1.10.1) | `7c23348` | `main` that built the whole 3 x 3 degrees and lost the FAA file |
| Before lidar heights and live sources (fgfs-mga 1.10.0) | `d7e9c4d` | `main` without lidar; then `fgfs-mga-buildings remove-lidar` (or `rm -rf ~/.local/share/fgfs-mga/lidar-venv`) to take the reader off the board |
| Before the building download fix (fgfs-mga 1.9.1) | `66aeca8` | `main` with the dead Georgia link and endless retries |
| Before Eastman buildings from public records (fgfs-mga 1.9.0) | `aa7f674` | `main` before `fgfs-mga-buildings`; or delete `~/.fgfs/fgfs-mga-scenery/Buildings` |
| Before the Seminole belly fix (fleet detail) | `77a853e` | `main` before the Seneca normal map was taken off and its wear kept off stretched and shared texture areas |
| Before OSM 3D scenery (fgfs-mga 1.8.0) | `032f33e` | `main` before the OSM layers were switched on; or set `OSM_LAYERS=off` in the config |
| Before wildlife round 2 (small birds, mga-wildlife 1.1.0) | `6b7daed` | `main` before branch `wildlife-r2`; undo with `git revert <commit>` (add-on files, `board-checks.json` wildlife rev 2) |
| Before lessons per plane, live-weather radar and the E6B | `5b9f5bc` | `main` before branch `fleet-lessons-radar-e6b` (mga-lessons 0.2.0, mga-fdlas 0.2.0, mga-wxradar 1.1.0, mga-efb 1.1.0, fleet specs) |
| Before the menu bar clean-up (mga-menu) | `66aeca8` | `main` before branch `menu-bar`; undo with `git revert -m 1 <merge>`, or drop `mga-menu` from ADDONS to keep the old menus |
| Before the Board window hid passed checks | `896d443` | `main` before branch `board-hide-passed`; undo with `git revert -m 1 <merge>` |
| Before board checks round 3 (Cabri light on the skids, satellite haze) | `d921b14` | `main` before branch `cabri-light-skids`; undo with `git revert -m 1 <merge>` |
| Before fleet detail map types (AO, gloss, glow) | `49176b6` | `main` before the occlusion, gloss and light maps and `fleet-detail` check rev 2 |
| Before the KEZM ramp start fix (fgfs-mga 1.7.1) | `effb76a` | `main` before the own airport data was put first in every scenery list |
| Before the wildlife add-on | `97cabd8` | `main` before `mga-wildlife` (branch `wildlife-in-sim`) |
| Before fleet detail (fgfs-mga 1.7.0) | `7bec3f9` | `main` with board checks round 2, KEZM scenery and career mode, before worn fleet textures and `--detail` |
| Before board checks round 2 | `14cca88` | `main` before the satellite dot fix, the Board window's fly-through-tool and reopen, and the Cabri weight limit |
| Before the Bigfoot fix (mga-career 0.1.1) | `af94011` | `main` with mga-career 0.1.0 |
| Before career mode | `dbe5be2` | `main` before `mga-career`, `--career`/`--bigfoot` and the `career-bigfoot` check |
| Before the board check fixes | `935f012` | `main` with the Board window, before the Cosmic-G500 folder copy, the G1000 publisher fallback, satellite tips and the reworked checks |
| Before the scenery round (KEZM airport data) | `14cca88` | `main` with the Board window and its fixes, before `world/airports` and `--ramp` |
| Before the Board window (fgfs-mga 1.6.0) | `809afc6` | `main` after the 2026-12-17 merge, before `fgfs-mga board` |
| Before the 2026-12-17 merge of PRs #17 to #24 | `92886de` | `main` with the cloud test bench, before FDLAS, sound fixes, strict jet tests, checklists and logbook, avionics, fleet round 4, sky round 2 and training lessons |
| Before the FDLAS add-on (branch `fdlas-phase1`) | `b63da16` | Docs-files commit on `main` |
| Before the strict jet criteria | `9327cac` | `main` before PR #19 (`test/strict-jet-criteria`); reverting PR #19's merge restores the old jet checks |
| Before checklists and student logbook | parent of the `checklists-logbook` merge (or close the draft PR) | Removes the seven written checklists, run-time tie pruning, `mga-logbook`, `--pilot` and `fgfs-mga logbook` |
| Before the docs files | parent of the commit that added this file | Documentation only; removing it changes no code |
| Before fleet round 4 | `92886de` | `main` after the cloud test bench, before liveries, Cabri G2 and launcher 1.4.1 |
| Before the 2026-12-17 cloud test bench | `9327cac` | `main` before `tests/bench/` and `bench-checks.yml` |
| Before the 2026-12-17 sound round | `9327cac` | `main` with Launcher 1.4.0, before the AeonWave NEON/signal fixes and the Arrow horn |
| Before the 2026-12-17 avionics round | `92886de` | `main` before the Seminole NXi, radar, flight bag and Panel Studio 0.5.23 (branch `avionics-round`) |
| Before the training lessons | `92886de` | `main` before `mga-lessons` and fgfs-mga 1.5.0 |
| Before Panel Trainer on its own | `3de3a14` | `training-lessons` before `--page` and `fgfs-mga trainer`; revert that one commit to drop only this |
| Before the ILS lesson | `35b20e0` | `training-lessons` before `warrior-ils-kmcn` and the approach lesson type; revert that one commit to drop only this |
| Before the 2026-12-17 launcher round | `b63da16` | `main` before Panel Studio and the launcher sound test / Demos patch |
| End of 2026-12-13 work | `2849ed5` | `main` before 2026-12-16 |
| Before the 2026-12-13 PR merges | `1739d38` | 2026-12-12 merge |
| 2026-12-10 checkpoint | `16e6178` | Carrier respawn fix |

## Undo mga-ambient 0.3.7 (Listen to list)
`git revert <this commit>`: Listen to goes back to the drop-down (0.3.6), which opens off the top of the screen at the window's normal place.

## Undo the wildlife add-on
- In the repo: `git revert <commit>` (the commit "Wildlife in the sim: mga-wildlife add-on ..."), then `bash launcher/build.sh`.
- On the board without a revert: Wildlife > Wildlife settings > untick Wildlife on, or take `mga-wildlife` out of the `ADDONS=` line in `~/.config/fgfs-mga/config`. Remove the files with `rm -r ~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-wildlife`. Nothing else on the board is changed by it.

## Undo fleet detail (fgfs-mga 1.7.0)
- Code: `git revert -m 1 <merge of fleet-detail>` on `main` (or reset to `7bec3f9` on a branch).
- On the board: `bash aircraft/fleet-detail/install-fleet-detail.sh --undo` (run it once per install to step back), or just fly with `--no-detail`; deleting `~/.fgfs/Aircraft/{PA28,SenecaII,R22}/Models/Detail/` and the `*-detail.xml` files also removes it. Stock aircraft files were never changed.
## Undo the scenery round (KEZM airport data)
- In the repo: `git revert` the two commits "KEZM ground network, ramp starts and real tower/ground radios" and "Board check for the KEZM ramp start", then `bash launcher/build.sh`; or go back to `14cca88`.
- On the board: delete `~/.fgfs/fgfs-mga-scenery` (or `bash install.sh --undo`); fgfs-mga then leaves it out and FlightGear goes back to fgdata's KEZM (it rebuilds its navigation cache once).

## Undo the board check fixes
- Code: `git revert -m 1 <merge of board-checks-fix>` on `main`.
- On the board: the Board update kept `~/.fgfs/Aircraft/PA28/Models/Cosmic-G500.bak-YYYYMMDD`; to go back, move the folder back over `Cosmic-G500`. Check results for the four reworked checks are kept by rev, so the old results come back with the old file.

## Undo career mode
- In the repo: `git revert <commit>` (the commit "Career mode and the Bigfoot photo hunt"), then `bash launcher/build.sh`.
- On the board, without a revert: take `mga-career` out of the `ADDONS` line in `~/.config/fgfs-mga/config` (or `fgfs-mga --addons "..."` without it), and delete `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-career/`. Your career is only in `~/.fgfs/Export/mga-career/`; delete that folder to start over.
- Only the 2026-12-24 Blender Bigfoot (mga-career 0.2.0): `git revert <commit>` ("Realistic friendly Bigfoot built in Blender"), or reset to `bb04485`; then Update in the Board window. Without a revert: `--prop:/sim/mga-career/bigfoot/model=box` brings back the box figure. The 0.1.2 files are also in `/mnt/project-files/fg-career/backup-bigfoot-0.1.2-8dd5ad6/`.
- Only the 2026-12-23 Bigfoot fix (mga-career 0.1.2): `git revert <commit>` ("Bigfoot beside the runway, brown"), or reset to `16668b7`; then Update in the Board window.

## Undo the Board window (fgfs-mga 1.6.0)
- In the repo: `git revert <commit>` (the commit "fgfs-mga 1.6.0: Board window"), then `bash launcher/build.sh`.
- On the board: `bash install.sh --undo` puts back the launcher and tools the last install replaced; the menu entry's backup is in that install's `desktop/` folder. What an Update did: `git -C ~/builds/fgfs-mga-repo switch -c before-update <undo point it printed>`, the `.bak-YYYYMMDD` copies next to `SenecaII`, `glass.nas` and the config, and each aircraft installer's `--undo`. Check results: `fgfs-mga board reset` (keeps a `.bak` of the results).

## Undo the 2026-12-17 merge of PRs #17 to #24
- One PR only: `git revert -m 1 <merge commit>` (find it with `git log --merges --oneline 92886de..main`; each is named "Merge branch '<branch>' into main"), then `bash launcher/build.sh` if it touched `launcher/`, commit, and on the board pull and rerun `bash install.sh`. Reverting #20 or #21/#22 also needs the merge fix `f820dc3` reverted, or the checklist test fails.
- All of it: `git revert -m 1 <newest merge>` and so on back to the first, or `git revert --no-commit 92886de..main` then one commit. A reset to `92886de` and force-push rewrites shared history and needs the owner's explicit OK.
- On the board: `bash install.sh --undo` puts back what the last install replaced; `bash aircraft/cabri-g2/install-cabri.sh --undo`, `bash aircraft/liveries/install-mga-liveries.sh --undo` and `bash aircraft/real-sounds/install.sh --undo` undo those installers.

## Undo a single merged PR
The PRs were squash-merged, so each is one commit:
```
git revert <commit>   # #12 6e9351a, #13 bfe8bd7, #14 f371d1f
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
- On the board: delete `~/.fgfs/Aircraft/SenecaII/PA44-180-nxi-set.xml`, `Models/PA44-180-nxi.xml`, `Models/Cosmic-G500/gdu2-seminole.xml` and `Models/Cosmic-TwinEIS/`; put back the older `glass.nas` copies if wanted (`git show 92886de:aircraft/fleet-round/built/SenecaII/Models/Cosmic-G500/glass.nas`); remove `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-wxradar` and `mga-efb`, or take them out of `ADDONS`; reinstall the launcher from `92886de` (`bash launcher/install-fgfs-mga.sh`).
- Panel Studio: `git checkout 92886de -- panel-studio` returns 0.5.22.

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
- Revert the merge on `main` (`git revert -m 1 <merge commit>`), or check out `5b9f5bc`'s copies of `launcher/addons/mga-lessons`, `mga-fdlas`, `mga-wxradar`, `mga-efb`, `launcher/board-checks.json` and `launcher/addons/tests`, and delete `launcher/fleet-specs/`.
- On the board: Board window > Update after the revert puts the old add-ons back in `~/.fgfs/FlightGear-2024.1-Addons-MGA/`. Lesson results and FDLAS recordings already written stay; they are only data.
- Radar only: Radar menu > Show the instructor's cells gives the old behaviour without any revert.
