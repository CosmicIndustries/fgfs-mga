# Decisions

## 2027-01-02: one guided board session in the terminal, built on the Board tool, rebuilds found by looking
- The session is a command of `fgfs-mga board`, not a new tool: it reuses its update, fly, mark and `board-checks.json`, so the Board window and the session share one set of results.
- Rebuilds run only when a look shows them due (patch not in the tree, build older than its source, library older than the repo's fixes), and only after the owner presses b. Nothing needs sudo. FlightGear's own `build.sh` stays the one that builds.
- A terminal session, not a window: rebuilds print for minutes to hours and a window would hide them; `script` keeps a terminal for fgfs-mga so its own lines land in the results.
- The session never kills FlightGear after two minutes: the owner ends each flight, because several checks need him to finish a step first.
- A board copy with its own commits is moved to GitHub's main only on a typed y, with its commits kept on a branch, so nothing is lost.
- Private work (the owner's IP builds) and tools outside fgfs-mga are not in the session queue; they keep their own install steps.

## 2027-01-02: KEZM's real pavement as an overlay model on FlightGear's ground, not a rebuilt airport
- FlightGear's airport ground is built once on its servers (TerraSync KEZM.btg, 2013); rebuilding the tile here would need terragear and the whole tile, and a TerraSync update could overwrite it. A model on top of it, in fgfs-mga's own scenery folder, changes nothing of FlightGear's and comes off with one command.
- Made on the board from the airport file and FlightGear's own terrain (fgelev), not shipped as a finished model, so it sits on whatever ground the board has and is made again when that ground changes (`--if-needed` keys on the source, the 2013 ground and the tool version).
- The 2013 stray taxiway is grassed over, not cut out, because the ground file can't be edited; the grass is drawn only where the real pavement isn't.
- No `Effects/lfeat` (FlightGear's airport-line effect with its polygon offset): it crashed FlightGear 2024.1.7 on a model on the bench. The lift (6 cm pavement, 9 cm lines) showed no flicker at 150 m or 1.5 km; if it flickers on the board, the lift goes up, not back to that effect.
- With no KEZM tile downloaded, nothing is made: fgelev answers sea level there, and pavement under the ground would be made, marked done and never drawn.

## 2027-01-02: B-17 engines as a patch to FGAddon's B-17, from the period manuals, YASim's limits worked around in the aircraft
- A patch (`aircraft/b17-engines/patch_b17.py`, Board Update step 4f), not an add-on, because the engines live in the aircraft's own YASim file, Nasal and pedestal; it backs up the six stock files outside the aircraft folder and undoes byte for byte. An install builds from the stock copy every time, so a newer package replaces the old edits, and a launcher update of the B-17 gets patched again.
- Fix the plane, not FlightGear ("fly the plane not the ship"): three YASim behaviours are worked around in the aircraft, not patched in FlightGear. The solver reads min/max-rpm as engine rpm while flight reads them as propeller rpm, so the reduction gear is folded into an equivalent propeller (gear 1, radius and moment x 0.5625). YASim starts every engine at 0.01 rad/s even in the air, which spins the propellers to 20,000+ rpm for a moment (stock too), so an in-air start holds the propellers at zero thrust until that dies down. YASim's governor runs backwards with a dead engine (it fines the blades), so the Nasal sets the governor the way that coarsens while feathering.
- Real procedure over convenience ("dont make it disney world"): the stock instant autostart (`}`) is gone; `}` is now the copilot running the checklist at the checklist's pace. START stays held while meshing (303rd BG SOP), prime only once it turns. Autostart off by default (there is none).
- Numbers from the period sources (303rd BG SOPs, AAF turbo notes, the B-17F amplified check list, Aero Vintage, 486th BG, Sally B), tested against the books ("tests over guesses"). Named estimates: the fine (low-pitch) stop 1.0, set from the ground run-up (46 in governs at 2,500 rpm, 28 in stays below the governor, a cracked throttle near 850 rpm); the flywheel's few seconds of cranking on MESH alone; the primer's rates; 150 rpm for the booster coil.
- The bench must draw terrain for any ground test: with the terrain draw mask off the tiles never load and FlightGear holds the flight model, so nothing on the ground moves (found here; in-air tests can keep it off).
- The stock approach speed (73 kt, about 60 kt stall) and the solver's "possible convergence problem" (stock has it too) are not changed; they are the airframe, not the engines.

## 2027-01-01 ATIS/AWOS on COM2 standby, not active
FlightGear loops an ATIS/AWOS broadcast while a radio is on it, as a real one repeats. A real pilot listens once and switches away. So the launcher tunes it to COM2's standby side and puts ground (or approach/departure) on COM2 active. Keeping the loop itself is the realistic part; leaving it on by default was not. Rejected: turning `/sim/atis/enabled` off (loses the broadcast), COM2 volume 0 (hides ground too).

## 2027-01-01: the daylight panel gets an eye-adaptation fill, not a new texture; fun lights stay optional
- The Warrior's panel is dark because of the stock "wood" finish the owner picked, drawn in shade with the camera exposed for outside. The fix stands in for the pilot's eyes adapting to the panel: a fill that follows the daylight and is strongest on the dark finishes, zero at night, so the panel lights and the flashlight still matter. The wood still reads as dark wood (16 of 255 on the bench), not a lit panel ("dont make it disney world"). Repainting the texture was not done: it would change the owner's chosen finish.
- The red map light goes through FlightGear's residual ambience (what the stock panel lights use), so it is invisible in daylight and shows at night, as a real one does. The EL wire and underglow are off by default, because a certified Warrior has neither.
- The underglow is drawn as a glow on the ground, because FlightGear's dynamic lighting (which real point lights need) is off by default and costly on the board; point lights are added too for anyone who turns it on.
- A start off every runway with the engine off is a parked plane (chocks, wheel secured, preflight to do), decided from FlightGear's own runway list, because the owner asked for the walkaround chores at taxiway starts. Tie-downs still only go on at parking spots ("keep it real").
## 2027-01-01: B-17 oxygen as an add-on, from the 1944 manuals, estimates named
- An add-on, not a patch to FGAddon's B-17, because FlightGear has no oxygen or hypoxia system for any aircraft and the B-17 has none to fix; the add-on is idle in other aircraft. A 2D panel, because an add-on can't put a 3D panel into the aircraft's cockpit.
- Numbers come from the AAF's own manuals and are tested against the manual's own figures ("tests over guesses"). Where a manual is silent the value is an estimate, named as one in `Nasal/core.nas`: AUTO-MIX share at sea level (0), cabin 8 C above outside air forward and 2 C in the waist, 14 breaths a minute, an unattended mask clogs in 20 min at -40 C, nail colour by saturation, time of useful consciousness below 26,000 ft from FAA AC 61-107B, walking 1 ft/s plus 10 s, a walk-around bottle good for 180 s (refilled at the station's recharger hose, which the manual says every station has), a moving crewman pulls his hose loose about once in 6 hours, a squeeze skipped 15% of the time, recovery in about 20 s on good oxygen, the copilot noticing a passed-out pilot in 12 s.
- Crew per system from the manual's worked examples (front right: copilot, bombardier, engineer), with the B-17G's ball turret on the right rear system as the manual gives for the G.
- The blinker follows the regulator's flow, not the man's oxygen, because the manual says so: a leaking mask still blinks and the nails tell the truth.
- Unconsciousness has no death or injury; a man stays out until someone revives him. The copilot revives the player's pilot, so a flight isn't lost to a dark screen.
- Oxygen checks every 5 minutes above 20,000 ft (303rd BG SOP) and every 10 minutes from 10,000 to 20,000 ft (inside the manual's 10-15); the copilot calls them (the manual: "Co-Pilot can help"), the bombardier if he can't (SOP).
- The crew, the stations and the checks are the B-17's real crew positions; nothing about guns, bombs or combat, as the owner asked ("without the war").

## 2027-01-01: each plane's checklist from its own handbook, numbers from the type certificate where the handbook is missing
A checklist is only right for one aircraft, so each fleet plane gets its own list in its handbook's wording and order rather than a shared PA28 or Seneca list. MGA's own checklists come first for the planes MGA flies, because those are what students use on the ramp. Where the flight manual itself couldn't be had (Zlin, Dromader, Ag-Cat, Air Tractors), the limits come from the FAA or EASA type certificate data sheet and the file says so; no speed or setting was guessed from general practice ("tests over guesses"). Short facts and item names only, no long handbook text copied.

## 2027-01-01: lidar trees always on; taxiway names follow the FAA diagram, positions left as the Gateway drew them
The owner flies the KEZM pattern by the trees at MGA and asked for them "on all the time". So no preset or flag turns them off (raw, which adds nothing at all, is the one exception), and 3 km is the least any preset plants, since the pattern reaches about 1.5 km abeam the runway. Planted trees are kept without an online tile check on plain launches, so always-on doesn't slow every start or need the network. For the taxiways, the FAA diagram is drawn to scale, so it was measured rather than eyeballed: the Gateway's A and B already sit within about 2 m, so only the one name the FAA doesn't use ("I") changed, through a named table in the converter rather than an edit of the copied source file.

## 2027-01-01: Warrior gear breaks by the certified descent-velocity margin, decided at the flight-model rate
The lawn-dart bounce is the aircraft's gear never breaking, so the fix is in the aircraft (gear limits in a JSBSim system and the struts' `strut_force`), not in FlightGear. The breaking speed comes from the certification rules (1.5 x the 14 CFR 23.473(d) limit descent velocity, with 23.727 and 23.303 as the margin) because Piper publishes no breaking load; c172p's way (a force guessed from a video) was not copied. The test runs in JSBSim every step, because a Nasal listener runs once a frame (10 fps on the board) and the nose kick is over in about a tenth of a second. Below the limit the struts use the stock numbers and formula, so normal and firm landings, bounces included, are unchanged (checked case by case against the stock aircraft). The in-air start's failed start-up trim was left alone: it is FlightGear trimming before the engine runs, and mga-airstart's measured trim was tuned with it in place.
## 2027-01-01: military TAFs decoded by the Air Force's own manual; only turbulence reaches the sim
- The military groups are decoded from AFMAN 15-124 chapter 1 and nothing else, because the user asked for tests over guesses: every table code is in, a group the manual doesn't define is listed as not decoded, and a TAF written against the manual is read as the manual would have it with a note. The manual's own example TAFs are the tests' expected answers.
- Only turbulence goes into the sim, on FlightGear's own scale from its weather dialog, because FlightGear has a turbulence property per weather entry and no general airframe icing; icing, the lowest altimeter and TX/TN stay on screen. Faking ice or pressure from a forecast would be the sim's world, not the plane.
- TEMPO layers stay out of the sim (they are intermittent, under half the period), and a TAF's layers only apply near its field (full within 5 statute miles, none past 10), because a TAF is a forecast for the aerodrome and its vicinity.
- The TAF is read again at launch, not stored with the plan, so an "every flight" plan always flies the current forecast.

## 2026-12-31: keep FlightGear's own menus through a reset, and log the reset instead of guessing its cause
FlightGear keeps the menu bar through its reset on purpose (an old bug fix), so mga-menu reuses what it made rather than rebuilding the bar. The two board resets had no cause in the log, so the cause is not guessed ("tests over guesses"): mga-launcher-extras now writes one line at each reset that says whether its own crash reset asked for it, and the crash and ground state at that moment.
## 2026-12-31: the double free fixed in SimGear, not in AeonWave's C++ header
The header's cache is right for file sounds; the fault is SimGear handing an in-memory sample the cache's Buffer and then making it own a second handle. So SimGear keeps in-memory buffers itself (12 lines in `soundmgr_aeonwave.cxx`) and the header stays as upstream ships it (the Nov 21 header change left FlightGear silent). Checked with AddressSanitizer before and after, not by reading the error count alone.

## 2026-12-31: slow ATC voices fixed in AeonWave, not by a SimGear pitch boost
The fault is AeonWave's rate tag, so it is fixed there, in one test: the tag follows the rate while the buffer is still empty, and AAX_FREQUENCY keeps its upstream meaning once data is in. The SimGear pitch boost tried Nov 21 (multiply the emitter pitch by the measured error) was dropped: it would be wrong whenever AeonWave did convert the buffer, and AeonWave caps pitch at 4. The header ownership change from Nov 21 stays out, because that attempt left FlightGear silent and the silence was never explained. Tested with SimGear's own sound manager first ("tests over guesses"). Small enough to offer upstream (adalinbv/aax) if the owner wants.


## 2026-12-31: Warrior cockpit items in the aircraft, walkaround items in a window
The PA28 model has nothing to click for belts, seat backs, drains, the stall vane or the storm window, so those live in one Walkaround and cabin window instead of new 3D parts; the yoke belt and the wheel hold go into the flight control system so they act on the FDM, not on the stick input. Things done outside are refused with the engine running, as on the ramp. Frost is a small heat model (glass, cabin, sky cooling, heater) rather than a switch, so it shows up only when the real air would make it. The panel brightness was not changed: the bench can't draw it reliably, and a change without a picture would be a guess ("tests over guesses"); the board check asks for a daylight screenshot. Only items a real Warrior II has: no taxi, logo or formation light was added.

## 2026-12-31: FlightGear next as a separate, add-on-free `--next` build
Built beside 2024.1.x with its own FGData, so a broken next never touches the builds that fly the MGA fleet. No MGA add-ons or patches yet: they are 2024.1 code, and porting them before next is shown to run on the Mali would be work on a guess ("tests over guesses"). The GL raise is on by default for `--next` only, because Panfrost reports 3.1 and FlightGear next needs 4.1+; the board probe showed the HDR shaders compile on the Mali that way. Test suite off on gcc 12 rather than patching an upstream test file.

## 2026-12-31: a repeated add-on folder loads once instead of stopping FlightGear
Fixed where FlightGear reads `--addon` (`options.cxx`), not in each launcher page that adds one, so any page or config that repeats an add-on is covered. Only an exact repeat (same real path) is skipped; two folders with one id still stop FlightGear, because that is a real conflict. Small enough (10 lines) to offer upstream later if the owner wants.

## 2026-12-31: OpenGL route for FlightGear next on the Mali-G610
- Raise Panfrost's reported version (env vars, per program) instead of Zink or software GL. Zink on PanVK gives GL 2.1; llvmpipe gives 3-4 fps on 4 x86 cores, less on the board. The probe shows FlightGear next's HDR path needs neither geometry nor tessellation once compute groups fit 256 threads.
- Keep any newer Mesa in `~/opt`, never system-wide (owner rule: never touch working drivers unverified). The board probe is the next real test; a full FlightGear next build on the board waits on it.
- PCIe graphics card: not pursued. RK3588 needs unpublished kernel fixes for AMD cards (no PCIe cache snooping, 32-bit DMA) and it costs money.

## 2026-12-31: port to FlightGear 2024.1.8 now; leave next (the HDR renderer) for later
- The "new render engine" is the HDR/PBR compositor on FlightGear's unreleased next branch. There it is the only pipeline (fgdata 787d8db0 "GLcore: Remove the Classic Compositor pipeline", e501e11f "GLcore: Remove ALS Effects and shaders", Nov 2024) and flightgear next requires an OpenGL 4.1 core-profile context (e730ac42, 42a439c4 "We now require the OpenGL core profile"). Its shaders are GLSL 330/430 with compute, geometry and tessellation stages.
- Mesa's Panfrost documentation lists the Mali-G610 at OpenGL 3.1 (OpenGL ES 3.1, Vulkan 1.4), so next can't make its context on the board. Not tested on the board itself (it was offline); a check there would be `glxinfo -B` for the core profile version.
- Our patches also clash in 17 files on next (6 of 10 FlightGear patches, 2 of 3 SimGear), next has no release date, and the fleet-detail effects inherit the ALS `model-combined-deferred` effect, which next removed. Vulkan/VulkanSceneGraph is not in any FlightGear branch (wiki stub; one developer's private plan on the devel list, Jul 2025).
- 2024.1.8 is on the same 2024.1 line, takes the 2024.1.7 FGData (FlightGear compares only major.minor), and brings real fixes (TerraSync shared objects, DDS-cache startup, threading crashes). It builds next to 2024.1.7 so the board keeps a working fallback.
- The launcher's UpdateChecker takes upstream's fix instead of ours: same crash fixed upstream, one fewer MGA change to carry.
- OpenGL 4.1 on the board (checked Dec 31): no Linux driver gives the Mali-G610 desktop OpenGL 4.x today. Panfrost: OpenGL 3.1. Zink over upstream PanVK: Zink needs Vulkan geometryShader for GL 3.2 and tessellationShader for GL 4.0, and PanVK on this Mali family reported both false (Mesa 26.2.4, Nov 2026); geometry-shader work for PanVK (libpoly) was presented at FOSDEM 2026 but no upstream release has it. Out-of-tree PanVK forks reach GL 3.2/3.3 through Zink on Android, and a Windows-only RK3588 driver claims GL 4.6 with emulated tessellation and no conformance results. `MESA_GL_VERSION_OVERRIDE` only changes the reported number; HDR's geometry, tessellation and compute shaders still need the hardware path. Software (llvmpipe) gives GL 4.5 on the CPU, far too slow to fly: the x86 bench draws ALS at about 3 fps.

## 2026-12-27: the launcher's EnGen choice copies fgfs-mga --engen
- "Engine sound: EnGen" sets the same `/sim/sound/path=Aircraft/<folder>/<id>-engen-sound.xml` as `fgfs-mga --engen`, so the two can't disagree, and the plane's -set.xml is never changed. A plane with no EnGen file keeps its own sound instead of failing.
- It lives in Settings > Sound as a drop-down (the owner asked for drop-downs), reached from the menu bar's Sound menu.

## 2026-12-27: every studio is a tab in one MGA Studio window
- One window opened from fgfs-mga (and the launcher's Setup menu), sharing Panel Studio's look, Python and offline switch, instead of separate apps, because the user asked for a studio for each thing and the board should run one Qt app, not six.
- The Weather Studio reuses the launcher's own live-METAR order and `winds-aloft.py`, and ports `mga-winds.nas`'s blend, so the studio shows the same numbers the sim flies; it does not keep a second weather source.
- Saved weather reaches FlightGear only through fgfs-mga's command line (`--metar`, aloft `--prop`s), and is left out when anything else sets this flight's weather, so a saved plan never fights the launcher window's Environment page, a carrier start or a demo.
- The Hangar uses published numbers with their sources and the installed flight model's engine and prop; no invented parts or tunes, and none of the user's own inventions (those stay in private repos).
- The launcher entry is an extra-tools file, not a launcher patch, so no FlightGear rebuild is needed for it beyond the menu-bar build.

## 2026-12-26: a menu bar with drop-downs; extra tools register themselves; the apply script merges
- The launcher keeps the sidebar for pages and gets a menu bar for actions and shortcuts to pages, grouped the way you work (Flight, Career, Training, Sound, Setup, Help), because the user asked for "logical drop downs" and the "..." menu hid its items. Every old menu item and shortcut stayed.
- Tools that aren't part of fgfs-mga add their own menu entry with a file in `~/.config/fgfs-mga/launcher-tools.d/`, so the public launcher names no other tool and runs only programs installed in your home or PATH from files you own.
- The board's FlightGear tree has drifted from the repo's stack (hand edits), so patches that need exact context fail there. The apply script rebuilds the repo's stages from the tree's own 2024.1.7 history and merges per file, keeping hand edits where they don't overlap and backing everything up, instead of asking the board to match the bench exactly. New launcher patches still go in as their own files; `make-launcher-bundle.sh` then remakes the bundle.

## 2026-12-26: fgfs-mga gui opens the same FlightGear as the flights
- One FlightGear for the launcher window and for flights, so a rebuild shows up in both; the old FGFS_BIN_SYSTEM choice stays reachable with FGFS_GUI_BIN or NEW_BUILD=0.
- The Career page's pictures are the planes' own preview screenshots from their -set.xml (no new artwork to license); the mission emblems are drawn new for fgfs-mga.

## 2026-12-26: the launcher's Career page reads fgfs-mga's career launcher, and Fly hands over to fgfs-mga
- One source of truth for the mission order and progress: the page asks `fgfs-mga career list --json` (the same code as the career window and the order check against progress.nas) instead of reading career.xml in QML.
- Fly runs `fgfs-mga career fly ID` and closes the launcher rather than setting the launcher's own aircraft and airport, because each mission needs fgfs-mga's options (career, lesson, add-on properties) and the board should never run two FlightGears.

## 2026-12-26: the launcher's sidebar is grouped like a game's main menu, and Help leaves it
- Fly / Activities / Setup follows what a pilot does: pick the plane and place, choose an activity (career, a lesson, a demo), then adjust the sim. Career sits first under Activities, the way MSFS puts its career on the main menu. Summary, Aircraft and Location stay the first three pages because the Summary page links to them by position.
- Help went to the ... menu (F1) and icons went to 36 px so the ten pages fit the board's screen without scrolling; scrolling hid Add-ons and Help before.
- Settings stays one page (its sections must exist all the time to collect their options) but is ordered this flight first, sim second, with group headings, instead of being split into two pages.
- The launcher runs fgfs-mga's own windows only by name (board, trainer, career), so a page can never start a path or arguments.
- The static-lod fix is a FlightGear patch, not an add-on workaround: FlightGear already listens to those properties and only forgot to pass them on, so the patch is two calls in the tile manager.

## 2026-12-26: the next-gen jets' cockpit muffling is a table too
- Same SimGear rule as the Arrow fix: a negative factor rises. 45 % in the cockpit keeps the old intent (1 - 0.55). The F-22 keeps separate inside and outside sounds, which already work.
## 2026-12-26: EnGen in the Arrow is opt-in (`--engen`) until it has been heard
- The user asked to make EnGen the default only once it works. Until a board listen passes, it is a separate sound file and a launcher option, so the Arrow's normal sound stays the tested real-recording one.
- The genome is shipped as JSON because the board can't run the analyzer (its scipy does not load); the installer copies it to a temp file because `make_fg_pack.py` only touches the home and temp folders.
## 2026-12-26: sound ramps are written as tables, not factor/offset
- SimGear 2024.1.7 adds a `<volume>`/`<pitch>` offset outside the min/max clamp and turns a negative factor into a rise. A ramp written with factor/offset/min/max only looks right; to get clamp(a x p + b, lo, hi) in the sim, the two generators now write a two-point (or, for EnGen's triangles, three-point) `<table>`. Chosen over rewriting the factor/offset numbers because a table is read the same way by everyone (and by SimGear `next`), and the end values hold outside it. Fixed in the aircraft's generated files, not in SimGear ("fly the plane not the ship").
- Checked line by line against `xmlsound.cxx` and `interpolater.cxx` at `c903a7b`.
## 2026-12-26: aircraft backups live outside the aircraft folder
A backup copy of an aircraft folder inside `~/.fgfs/Aircraft` is a second aircraft with the same id, and both the launcher's search and FlightGear's own can load it; a renamed folder then cannot find its own `Aircraft/<folder>/` files. So `fgfs-mga board` keeps folder backups in `~/cosmic-fleet/backups` (where the F-22 installer already keeps its), moves the old ones there (no delete), and the launcher picks the folder named for the id and never a `.bak-` path, in case a copy is ever made by hand.
## 2026-12-26: career missions open in order, but only in a real career
The order (lesson, Bigfoot, fish survey, fly release, ag) follows a pilot's path from training to paid photo and survey flights to commercial contract work. It applies only with the career on and outside the test career, so free flight, board checks and tests keep every mission. An existing career's past lessons and flights count the first time, so nobody repeats work. Ag spraying waits for its season (March to November) rather than being opened in winter: that is when the farm work is booked. The career launcher only reads the career's files and runs `fgfs-mga` with the mission's words, so the sim stays the one place that grades and pays.

## 2026-12-26: the fish passage survey pays nothing and draws a route, not a design
It's a volunteer-style survey: no pay figure is invented for it, and there is no timer or score, so it stays calm. The bypass route comes from the federal dam inventory, USGS's river map and OpenStreetMap's shorelines, and its slope is checked against the published 1:30 limit for American shad; the README says plainly that no ground survey, flow study or landowner check went into it. The user cleared the fish bypass for this public repo; nothing else from their ideas goes with it.

## 2026-12-25: the wub-wub easter egg's visual, audio, and force-feedback cue all read one Nasal-written envelope
Three different FlightGear subsystems (sound volume, a model animation, and an external force-feedback bridge reading a UDP property stream) each need their own number to react to. Computing the wobble three times, once per consumer, would drift out of sync the first time one of them changed. Nasal/wub-wub.nas computes it once (a cubed sine) and writes it to a single property; everything else only reads.

## 2026-12-25: Santa's plane crosses clear of the aircraft and never strikes
The user's Christmas Easter egg is drawn to be seen, not to be hit: it crosses 400 m ahead and 60 m above (150 m above the ground at least) and has no strike model, so it cannot end a flight or skew strike statistics. The towed plane's engine is off and its propeller parked, and the team flies at 78 kt, above that plane's engine-off stall, so the picture holds together. It picks its side in turn instead of drawing from the add-on's random numbers, so adding it leaves every animal's seeded behaviour as it was.

## 2026-12-25: stronger force feedback keeps the airspeed-squared law; the twist rudder gets a curve, not a lower limit
- Control loading stays a spring that grows with airspeed squared (hinge moments follow dynamic pressure), so it isn't made the same at every speed. What changed is how much of the stick's strength it gets: the device gain no longer throws away 30 %, the slider default is higher, and the parked floor is a quarter of the slider (a real PA-28's controls are centred by bungees and friction, not left limp).
- A file holding exactly the first defaults is treated as never tuned (the GUI saves every key), so the user gets the new strengths without being asked; any changed value means someone tuned it, and the file is left alone.
- The twist rudder is softened with a dead zone and curve, not a lower end limit or less sensitivity, so full twist still gives full rudder for crosswinds and spin recovery. Only a twist gets this; pedals have the travel and stay straight. The PA-28's pedal-linked nosewheel steering is real and stays.

## 2026-12-25: songbird kinds by Georgia's breeding counts; the rest stay plain brown
The colour swaps follow Partners in Flight's Georgia breeding estimates, the one source that counts every common songbird in the state on the same footing. Only the 15 with a million or more get their own colours; the long tail (63 species, a quarter of the birds) stays a plain brown "small songbird" rather than guessing at 63 colour schemes. The mix is used only inside Georgia, because it is Georgia's; elsewhere every flock is the plain songbird until that place's counts are loaded. Winter visitors wait for a winter count (PIF counts breeding birds only).

## 2026-12-25: Listen to is a list, not a drop-down (mga-ambient 0.3.7)
- A plib drop-down opens upward when it decides there is no room below, and can't scroll. At the window's normal place half of Listen to's 13 layers were above the screen. A five-row list with a scroll bar stays inside the window wherever it is dragged, and every layer can be reached. Found by a bench test with a real mouse, not by reasoning.

## 2026-12-25: buildings where FlightGear has no terrain are left out, not guessed
The building tool now borrows the nearest found ground for a missed point, as the fence tool does. Where fgelev finds no terrain in a whole map square, those buildings are left out and counted: unlike a fence piece, mga-wildlife can't place them later, and a building at a made-up height floats or sinks.

## 2026-12-25: a missed fence height borrows its neighbour's, not a guess
Where fgelev finds no terrain, the fence tool could retry (it would miss again: the tile isn't there), drop the piece (a real fence would vanish), or borrow the height of the nearest point fgelev did find on the same piece, a few metres away. It borrows; a piece with no found point is handed to the add-on, which finds the ground in the sim, as it already does when fgelev is missing.

## 2026-12-25: a wholly new aircraft needs its own board-install step, not just a repo folder
- Every other fleet aircraft in `fgfs-mga-board`'s install steps overlays files onto a stand-in the user already installed from FlightGear's own launcher - the step only ever refreshes an existing folder. The Cosmic UFO has no such stand-in, so a plain `refresh_tree()` guarded by "stop if missing" would never install it at all. Its step instead copies the whole folder fresh the first time (no backup - nothing to back up), then behaves like the others once it exists.

## 2026-12-24: the East Beach UFO is a variant of the stock `ufo` flight model, not a new FDM
- The user's own point: "notice theres already in ingame ufo for camera work make a variant." FlightGear already ships a frictionless, inertia-less, no-engine FDM built exactly for camera/observation work; reusing it (`flight-model = ufo`) with our hull swapped in is both less code and a better fit for "camera work" than scripting a position loop by hand. This also means the craft is pilot-flown and free, not an autonomous replay of the sighting's recorded flight path.
- Hull proportions and real-world scale are carried over from the `CosmicIndustries/Patents` repo's Three.js reconstruction rather than re-derived from the witness account a second time: that model's own witness-figure calibration (`CRAFT_SCALE = 2.4`) is the single source of truth for size, so the two reconstructions can't quietly drift apart.
- Built with `fleet-round/src/fleetlib.py`'s existing primitives (unchanged) rather than a new geometry library, reusing a pipeline already proven elsewhere in this repo.
- Follow-up the same day: this entry first named the private project that pipeline was proven on; reworded once the history scrub below enacted "that name stays out of this repo, quoted or not."
## 2026-12-25: sea life only where NOAA counts place it; no sharks, fish or rays
The pack has seven animals. Dolphins and whales are drawn because NOAA stock assessments count them in the places asked for (the Georgia coast, the Western Atlantic carrier area, Hawaii), and because from an aircraft you do see their backs and blows. Sharks, fish and manta rays are left out: they are seldom seen from the air and no counts exist to place them by, so drawing them would be a guess. Counts are turned into densities over areas the reports don't give; each such step is marked as an estimate in the code. Carrier areas without counts get nothing rather than borrowed numbers. The approach-rule tips quote the federal limits because a pilot flying low over a right whale or a Hawaii humpback is really breaking them.

## 2026-12-24: in-air starts run the aircraft's own panel state, then a measured trim; no JSBSim trim
An in-air start should look like a pilot who is already flying: engine running, cruise power, trimmed. The aircraft's own ready-for-takeoff state is used where it has one, because it knows its own switches, avionics and starter; the add-on only fills in what it can't. The level trim is a number measured on the bench per aircraft, not a controller, because a trimming loop rocked the nose and JSBSim's trim stops FlightGear when it fails. Aircraft without a measured number keep their own trim.
## 2026-12-24: the fence cache stays where it is; FlightGear is let read it
FlightGear refused the fence file because it sits outside its folders. Two ways were weighed: move the cache under FlightGear's home folder, or pass that one folder with `--allow-nasal-read`. The second was chosen: the cache stays in one place for the downloader, saved copies from earlier flights keep working, and FlightGear is let read only that folder, by its real path. Rejected: copying the file into FlightGear's home each launch (two copies to keep in step).

## 2026-12-24: lidar trees need random vegetation on; its density at 0 keeps FlightGear's made-up forest out
FlightGear draws a TREE_LIST only through its tree effect, which needs random vegetation on. Turning it on at density 0 draws the measured trees and none of FlightGear's guessed ones, checked on the bench with and without. A site model from an older version is removed on any launch rather than waiting for a --buildings launch, because a plain flight kept drawing the broken one.

## 2026-12-24: campus roofs from the USDA photo, fetched live; walls plain; no made-up security features
The roof photo is USDA NAIP (US public domain), asked from the national image service each launch like the other sources, not a copy in the repo. 1024 px is the most it gets, because that already matches the photo's own detail over the site. Walls stay one colour, because a photo from above shows only roofs. The user asked whether to add fake gates or hide paths; the model draws building shapes only, so there was nothing to hide, and made-up gates would be the one part that isn't real.
## 2026-12-24: cottontails at the low end of the published range; Easter eggs only in Denominational
Published eastern cottontail densities run from 0.46 to 8.09 per acre, and the top is from islands or enclosures. Georgia's rabbit harvest fell by about three quarters from the 1960s to 2002-03, and GA DNR says the populations declined with habitat change, so the low end is used, and the split by habitat is marked as an estimate (the user's rule "moral and ethical tests over guesses"). The Easter eggs follow mga-seasons' Holiday moon setting, as its own Easter egg moon does: the user made that setting "for respects", and Easter is a holy day, so the default shows none. Thanksgiving is a civic day and keeps its hats; the deer's red noses follow mga-seasons' own Red nose switch, which mga-seasons keeps apart from the Holiday moon setting. Rejected: eggs on every Easter for everyone (it would put a holy day's symbol in front of people who chose Non-denominational).

## 2026-12-24: AC3D axes checked against SimGear's own loader, not assumed
The campus model was written with height on the AC file's third axis because the code assumed the file holds FlightGear's model frame. Checked instead against SimGear's `ACProcessPolicy` (y-up to z-up) and osm2city's writer (-north, height, -east), and the test fixture now follows osm2city, so a test that agreed with the code's own mistake can't pass again.

## 2026-12-24: Eastman's wildlife picked by FAA hazard rank; estimates said plainly
For "Eastman's own wildlife" the species were chosen by FAA AC 150/5200-32C's hazard ranking among those that live around KEZM: black vulture (4th) and turkey vulture (8th) in the air, wild turkey (15th) on the ground, with deer (1st) and coyote (21st) already in. Feral hogs were added because Georgia DNR reports them in every county and they cross runways at night. Vulture numbers come from a measured transect study (Stolen 2000); turkeys from NWTF's state total spread over land. Hogs use UGA Extension's Georgia total (200,000 to 600,000), the middle of it spread over the state's land; only the split by habitat is an estimate. Every value that has no measured source is marked ESTIMATE in the code and README and is told to the user as such (the user's rule: "moral and ethical tests over guesses"). The models are made in code (no free animated vulture, turkey or hog was reachable; Sketchfab needs a signed-in download). Rejected: Canada geese and red-tailed hawks this round (they need flight models of their own; next after rabbits).

## 2026-12-24: the landing light and engine scare animals, as research says
The board showed deer ignoring the landing light. The user wants what a careful pilot really does to avoid strikes to work in the sim. Measured work on lights is on birds (Canada geese, Lunn et al. 2025: earlier detection, longer flight distances, escapes away from the vehicle); for deer, headlights alone are known to be a weak cue (the "deer in the headlights" stare). So in the beam at night animals notice sooner (and stare first, then run sooner) and cross less; the deer numbers are estimates and say so. Engine power alerts and startles nearby animals (estimate). Rejected: lights making deer always flee at once, which the research does not support.

## 2026-12-24: holiday extras by the sim's date, tied to mga-seasons' switch
At the user's ask, one deer per herd has a red nose on December 24 and turkeys wear hats and are pardoned on Thanksgiving. They follow the sim's local date (like mga-seasons' red nose) and the same Seasons > Red nose on / off switch for the deer, so one switch covers every red nose. Only the first deer of each herd, so a herd still reads as deer.
## 2026-12-24: holiday moon settings and each faith's own calendar
The user asked for a denominational and a non-denominational setting "for respects", named in their words. Non-denominational is the default, so nobody sees a holy day's symbol unless they choose it. The denominational set takes days from several faiths, not one, and each costume is that tradition's own festive symbol (hanukkiah, fanous, diya, red lantern, lotus, Pascha's red egg, Yule wreath), not a joke. Dates come from each calendar (Hebrew, Umm al-Qura, Hindu, Chinese, Buddhist, the two computus rules), never estimated; where communities keep a day differently the README says which calendar the costume follows. The moon fix went in on the user's rule to fix what isn't real: the costume is placed by whichever geometry the build draws, read from a flag the fixed build sets, so the board stays right before and after its rebuild.

## 2026-12-24: military jets fixed against published data, unknown shapes marked as estimates
- The afterburners are modulated because the real F119, F135 and F414 are; an on/off burner was the cause of every failed supersonic trim. The SR-72's only published figure is Mach 6, so its scramjet thrust now falls past Mach 6; the curve between the points is an estimate and says so. The F-22's control laws close on inertial (gyro) rates, as a real fly-by-wire jet does; the generated jets already matched the JSBSim F-16 in turbulence and were left alone. Test-harness faults (speed hold, start speed, the board script's brake step) were fixed in the tests, not by changing the aircraft. `built/` was patched only where these fixes touch it, because it has drifted from `build.py` output and a wholesale rebuild would change unrelated things.

## 2026-12-24: holiday moons drawn as a model in front of the moon
FlightGear loads its moon texture once and can't swap it while flying, so the costume is a small glowing model kept every frame on the line from the eye to the moon, 2 km out, a little bigger than the moon so the real one doesn't show at the rim. It is placed with the same geometry FlightGear's sky uses for the moon (not the true sky, which differs by up to about half a degree), so it sits on the moon you see, and it hides behind broken or overcast cloud above the eye (a model 2 km away would otherwise show through cloud that hides the moon). The days are the ones the user named (Halloween, Christmas, Easter) plus New Year's, Valentine's Day and St Patrick's Day for the "etc"; Thanksgiving is left to the wildlife turkeys.

## 2026-12-24: the Warrior's stock wind and avionics fan are tidied, not removed
- Both are real sounds: airflow grows with airspeed, and a panel fan is heard in a quiet cabin. What was wrong was the stock levels: airflow noise at 0 kt and outside the plane, and a fan near engine loudness outside too. The fix keeps both and puts them where and how loud they are heard ("fix anti-realistic behaviour but don't make it Disney World"). The fan's level comes from a comparable 24 V blower's datasheet (Delta BFB0524HH, 45 dB(A)), since no measurement of the Piper part was found; a measurement in a real Warrior would replace it.


## 2026-12-24: history rewritten to take the user's IP out
- The user chose to scrub history ("Scrub history", "All three"), reversing the earlier "move, don't rewrite" choice for the two private aircraft folders. All branches were rewritten so no public commit holds them; commit hashes from Nov 26 on changed and the docs were updated to match. The pre-push IP Ledger check now runs before every push so a rewrite isn't needed again.

## 2026-12-24: Quaternius animals baked into frames
The user sent Quaternius' CC0 pack. FlightGear can't play a rig, so each animation is posed into a handful of frames and the add-on switches between them (the usual FlightGear way for animated AI animals). That makes the deer file about 10 MB (does and bucks, 32 frames each); the glTF sources stay out of the repository and the bake is redone with `tools/quaternius_models.py --src DIR`. Bucks use the pack's Stag (a red-deer rack) as the nearest buck it has; the coyote is its Wolf at a coyote's size and colour; the frog stays home-made because the pack has none.

## 2026-12-24: ground animals built here, not downloaded; fences only from real data
The plan was free CC0 rigged animals (Quaternius). Those sites and Blender's are refused by the cloud bench's network, and FlightGear has no skinned animation to play a rig, so the deer, coyote and frog are made in `tools/ground_models.py` with jointed legs that FlightGear's own rotate animations drive (light: 310 faces for a deer). If the user sends a Quaternius pack, its meshes can replace these with the same joints. Fences come only from OpenStreetMap ("Use real fence data"): none is ever invented, so most small Georgia fields, which have none mapped, stay open to deer as they are in life.

## 2026-12-24: bug drop jobs fly the real programs where they are
- Sterile insect release jobs sit over the real program areas (Los Angeles, Tampa Bay, Miami, the south Texas border) and are taken within 60 nm, so the pilot ferries there as the contract crews do; the release altitude, line spacing and density are the published ones, and what isn't published (screwworm spacing and altitude, all pay) is marked as an estimate. Beneficial insects are left out because no fixed-wing release program was found.

## 2026-12-24: farm subsidies show up as work and as the fuel credit, not as payments to the pilot
- USDA programs (crop insurance, ARC/PLC, EQIP) pay farmers. In the career they drive the work that exists (EQIP practice 340 is why fall cover crop seeding is offered) and the pilot's real tax break is the Form 4136 farm fuel credit, taken by the In-game Revenue Service. Demand follows each crop's world price against its own 5-year average; that link is labelled an estimate. Pay uses the 2026 Iowa custom rate survey because Georgia publishes none. Prices come from FRED's keyless CSV (the IMF series), fetched at most once a day, with a saved copy when offline.

## 2026-12-24: the user's IP stays out of this public repo
- The user's rule: "dont make any ip public". Work the user treats as their own invention is built in private repositories, never here. Two aircraft folders were moved out on this date.
- History was not rewritten: the user picked the move, which keeps every commit hash (and the rollback points in these docs) valid. Removing the folders from `main` does not undo the earlier public dates.

## 2026-12-24: dogs and voices are single sounds placed in the world and carried on the sim's wind
- They are real at airfields, so they are kept, but as occasional single sounds at a random distance and bearing, not left inside a loop where they would repeat. The level is the source's published level spread over the distance, with air absorption, the cabin, and the sim's own ground wind: downwind a little louder, upwind much quieter in the shadow zone (after Embleton 1996), so the same dog can be clear or gone depending on the wind.
- How often they happen has no good published figure for a light-aircraft ramp, so the rates are our estimate, marked so in `model.nas`, for the user to tune by ear.

## 2026-12-24: career taxes use the real rules under a fictional name
- The user asked for "the ingame revenue service". It runs the real 2026 federal and Georgia rules for a sole proprietor so the career carries real paperwork, but it is named the In-game Revenue Service and says it is a game, not tax advice. Figures live in `data/tax-rules.xml` with their sources, so a new year is a new block, not a code change. Dates follow the computer's clock like the ledger, not the sim clock, so a time-of-day change in the sim can't skip a due date.

## 2026-12-24: steady hiss under animal recordings is gated, not the whole sound filtered
- Field recordings of birds carry a constant floor (recorder noise, a far road or stream) that levelling turns up with the calls; the user heard it as constant white noise. A spectral gate learnt from each recording's quiet moments takes it down by at most 15 dB and leaves the calls; some air stays, as outdoors. Rain, wind and insects are steady sound by nature and are not gated. A Listen to list lets the user hear each layer alone, so a sound can be traced by ear rather than guessed.

## 2026-12-24: ambient wind follows the sim's current wind, and a failing refresh is shown, not hidden
- The board kept stormy wind after a change to fair weather: the add-on read `/environment/config/boundary/entry[0]`, which FlightGear does not reset on every weather change and Advanced Weather does not use. The wind at the aircraft (`/environment/wind-speed-kt`, `-from-heading-deg`) is what the pilot hears, so it is read first; the boundary entry is only a stand-in for the ground wind when flying high under the basic weather.
- A Nasal error in the once-a-second refresh used to freeze the levels silently. Now it fades the sound out and names the failing stage on the Status line, so a fault is visible on the board instead of looking like dead controls.
- Wind and outdoor layers get a low cut before levelling: microphone buffeting (30-300 Hz) is not the sound of the place, and A-weighting under-counts it, so it was boosted. Rain was left alone at the user's word ("the rain is good").
- Cabin rain parked is now 4 dB under outdoor rain, after the user's "definitely dont feel a cabin buffer". It is an estimate, as the old +6 dB was; the airspeed rise stays.

## 2026-12-24: ambient loops are varied below hearing, and close intruders are cut by a spectrogram
- Variety comes from the real recordings, never from made-up sound: more clips from every kept recording, a shuffled order, a 0.75 dB level change per clip and, for steady sounds only, 0 to 1.8 % speed (about a third of a semitone at most; under what a listener notices in rain, wind or insects). Birds keep their real pitch, since their songs are species-specific and two-voiced.
- The spectrogram pass removes close, loud intruders (a voice, a dog, a car) that the level pass misses; faint distant ones stay. Each animal layer's own range is left out of the check, because its calls are short harmonic bursts by nature. Distant dogs and airfield voices are real and will be their own occasional sounds carried on the sim's wind, not left to chance inside a rain loop.

## 2026-12-24: the leftover ambient-sound branch is left to the user to delete
- The user said "delete the branch". GitHub access from the cloud session refuses branch deletes, and a refused step is not worked around, so the user deletes it on GitHub. Nothing on `main` uses it.




## 2026-12-24: career photos are listed with the Logbook, not written into it
- The FlightGear Logbook add-on is a third-party add-on with its own database; fgfs-mga only reads it. Photos live in mga-career's own `photos.jsonl` and `photos/`, and `fgfs-mga logbook` lists them under the flight whose time covers them. The Logbook keeps only flights that leave the ground, so ground photos are listed apart.
- Board checks run in a separate test career (`--career-test`), so a check never changes the user's own balance, ledger, photos or buildings.
## 2026-12-24: the radar shapes the rain inside Advanced Weather's volumes; FlightGear is pointed at an NWS METAR source that answers
Advanced Weather gives each rain volume one value from edge to edge, so the radar drew boxes. FlightGear says nothing about where inside its volume the rain is heavier, so the radar now shapes it: fading edges, ragged outlines, round corners and patches that average FlightGear's own rate and never exceed 1.6 times it, all inside the volume. That is our model, said so on the README, and it adds no rain anywhere FlightGear has none. For live weather the launcher keeps FlightGear's own fetching (it updates every 15 minutes) and only points it at the first National Weather Service source that answers from the computer, aviationweather.gov's data API before tgftp, and prints which answered. Passing the launcher's METAR with `--metar` was ruled out: it turns live updates off.

## 2026-12-24: ambient sound is an add-on with real recordings at real levels
- An add-on, not edits to each aircraft's sound file: it works in every plane, and the user's rule is to fix the aircraft and add-ons, never FlightGear's world. FlightGear has no add-on sound file, so it plays through `play-audio-sample` queues (two per layer, sine-faded clips half a slot apart, live volumes), which gives steady beds without gaps and instant changes.
- Levels are real ones, set from published dBA ranges against a light-aircraft cabin in cruise (92 dBA = gain 1.0, the engine pack's level), so birds are 30-40 dB under a running engine, as in life. A trim slider exists, default 0 = real. Nothing plays that the sim's state doesn't call for (no rain without rain in the weather, no birds at night or high up).
- Only CC0 and CC BY recordings, checked on each sound's own page at download, credited per clip. Recordings are downloaded and cut on the board rather than kept in the repository: the cloud session can't reach Freesound, and the cutter chooses the stretches itself (steadiest for beds, busiest bird band for song) so the result is the same wherever it runs.
- Season tables are for the south-eastern US (MGA's fields). Elsewhere they are only a rough guide.

## 2026-12-24: the creepy Bigfoot is an Easter egg at night, never the default
- The user's pick ("Both"): always in the 3 AM hour of sim local time, plus about 1 in 10 hunts after dark. Daytime hunts stay friendly so the default the user asked for ("makee me want to hug him") holds. Sim time, not the computer's clock, so a pilot can set the sim to 3 AM to test the legend.
- Later the same night the user added "also only on haloween": he only comes on Halloween night (sim local Oct 31, and Nov 1 until 6 AM, since the night runs past midnight). The joke start tip stays all year.
- The "removed creepy Bigfoot" line is only an in-sim tip. The real CHANGELOG stays an honest record.

## 2026-12-24: Bigfoot is built in Blender from a script, shaped on published jaw data
- Two Higgsfield text-to-3D jobs timed out; the user chose "Build him in Blender". A script (`tools/make_bigfoot_blender.py`) rebuilds him the same way every time, so later changes are reviewable diffs, not a hand-edited mesh.
- Gigantopithecus blacki is known only from teeth and four partial mandibles, so the jaw follows the published tooth sizes and mandible ratios (Zhang and Harrison 2017; Frayer 1973 from Woo 1962). Corpus height (about 80 mm) is derived with an assumed corpus breadth; it is marked derived in `data/gigantopithecus-jaw.json`.
- The user wanted him friendly ("make me want to hug him"): soft brow, round cheeks, brown eyes with a catchlight, a small smile. The first pass (called creepypasta) is kept as an opt-in model, not deleted ("dont waste something good").
- Upright, as Bigfoot is in the hunt's stories; the real animal probably moved on all fours. 2.74 m kept from the earlier model.
## 2026-12-24: test flock looked far too fast on the board; measure before changing flight
The bench flew the same test flock at the board's frame rate and measured real sparrow speeds (8 to 11 m/s, climb near 0) both in the kernel and as drawn. Slowing the birds would make them slower than real sparrows ("dont make it disney world"), so flight is unchanged in 1.2.2; the window and log now show the flock's speed as drawn, timed by the real clock, so the board's next run shows whether the birds really move too fast there or only look it.

## 2026-12-23: far wildlife is drawn at the size the eye would see, not smaller than a pixel
A real 15 cm bird a few hundred metres off is a dark dot a pilot sees; on a 1920-pixel screen it falls between pixels and vanishes. The add-on draws it at least 2 pixels long, never more than 4 times its size, at its real size close in, and not past 550 m, where the eye loses it (1.2.1; 1.2.0 had 6 times and 900 m). Considered: leave it at real size (rejected: a real sight disappears because of the screen, not the world).

## 2026-12-23: the E6B's FROM SIM uses book cruise numbers until the plane is flying
Before takeoff the sim's airspeed and fuel flow are 0 and a parked plane's track is noise, so they can't plan a flight. The book 75% cruise TAS and fuel flow are what a pilot puts in a paper E6B on the ground, so FROM SIM uses them (each with its source in the fleet table) until the wheels are off and TAS is at least 30 kt, then the sim's own numbers. The course comes from the flight plan, else the departure runway, never from the ground track. Planes with no published cruise figure get no invented one: TAS stays 0 and the page asks for it.

## 2026-12-23: lidar roofs from single returns only
The Georgia 2017 survey leaves many tree tops unclassified, so "not ground, not vegetation" isn't enough to find a roof. A solid roof returns the laser pulse once, while a canopy splits it into several returns; on the real Eastman data the outlines that measured over 18 m almost all had few single returns and lots of vegetation. So roofs are single-return points, and an outline where they are too few is left to the next height source rather than guessed. Microsoft's image-based height has the same tree problem, so over 12 m on a house-size outline it is not used.

## 2026-12-23: the launcher tells Red Griffin ATC each fleet plane's type
Red Griffin ATC stores one aircraft type for every plane, so after a twin it treated the Warrior as a twin (faster pattern and approach speeds). The fix stays on our side: the launcher writes the type for the fleet plane being flown into Red Griffin's own settings file, from the engine counts in our fleet specs, and leaves Red Griffin's code alone. Helicopters and the single-engine turboprop ag planes get "Small single engine", the closest of Red Griffin's types to their real pattern speeds.

## 2026-12-23: extra buildings within 15 km of the start
The board run showed 2.48 million Microsoft footprints in the 3 x 3 degree tiles, too many to build or draw on the board. FlightGear draws buildings only within about 9 km, so 15 km around the start covers what you can see over Eastman with margin and keeps the build to tens of thousands. Lidar heights stay at 6 km (about 1,200 tiles and 4 minutes the first time); buildings between 6 and 15 km take the FAA, Microsoft or default height. Both distances are in the config (BUILDINGS_KM, LIDAR_KM).

## 2026-12-23: group the add-on menus at run time, not by editing each add-on's menu file
Each add-on keeps its own menu file, so it still works alone or without mga-menu; mga-menu only moves menus it can match to an add-on's own file, so FlightGear's and the aircraft's menus never move, and third-party add-ons (ATC, logbook) are grouped without editing their files. Back to menu uses FlightGear's own restart-launcher-on-exit rather than a wrapper, because fgfs-mga execs fgfs (same process, kept for the force-feedback and audio fixes) and can't act after it exits.


## 2026-12-23: lidar heights from USGS 3DEP, and every source checked live on each launch
The user said yes to installing a lidar reader and asked for live data. USGS 3DEP is the public, measured source for Georgia (2017 survey over Eastman) and its Entwine copy on AWS lets us read only the tiles over the buildings, at a density that is plenty for a roof, so the board downloads a few hundred MB once instead of whole survey tiles. Height is the 90th percentile of roof points minus the median ground around the footprint, which ignores trees and noise and a stray chimney. Lidar ranks above the FAA file because it measures the building itself (the FAA's height includes antennas on top). The reader (laspy, lazrs) goes into its own venv from wheels only, so nothing system-wide changes and one command removes it. "Live" means each launch asks every source whether it changed and downloads only what did; a source that can't be reached is skipped for the rest of that run and its saved copy is used, said in the output, so an offline board still starts quickly.

## 2026-12-23: footprints from Microsoft's Global ML release, fetched by map square; refusals stop at once
Microsoft closed public access to the old US-only release (HTTP 409). The Global ML Building Footprints release is the maintained one (2026 updates added US footprints and height estimates), its licence is CDLA Permissive 2.0, and it is split by level-9 quadkey, so the board downloads only the squares around the start instead of all of Georgia. Its height estimates come from imagery, not public records, so they rank below a heights file and the FAA's measured heights and above the size-based default, and the build report counts them separately. A server that refuses (4xx) is told once and the flight goes on with the OpenStreetMap buildings: a missing download must never stop the sim.

## 2026-12-23: a passed board check comes back only when the files it covers change
Hiding passes cuts the list to what still needs flying. Watching each check's own folders, not the whole repo, keeps unrelated rounds from bringing everything back; the cost is that a check depending on a file outside its `covers` won't come back by itself, so those changes still bump `rev`. Passes the user reports in chat go in `confirmed` in the repo, because Claude can't write the board's own results file.

## 2026-12-23: no normal map on the Seminole; clean paint where the texture layout is stretched or shared
The stock SenecaII mesh does not give ALS usable tangents, so its normal map shaded the undersides near-black on the board and crashed the bench. Scratches and chips still show in the dirt masks, which need no tangents; dropping the relief is better than wrong lighting. Where the stock layout squeezes the belly into a sliver or makes the top and bottom of a wing share texture, wear tied to one place would be wrong on one side, so the bake leaves those texels clean (a little dust allowed) instead of guessing. Fixed in the aircraft package only; the stock model's UVs and the livery are untouched.


## 2026-12-23: missing buildings come from Microsoft's footprints, heights from public records only
OpenStreetMap misses most rural Georgia buildings. Microsoft's US Building Footprints are real outlines (ODbL, the same licence as OpenStreetMap), so they fill the gaps without invented towns ("don't make it Disney World"). They go into FlightGear's fast BUILDING_LIST kind, so a whole county costs little more than OSM houses do. Heights: the user asked for public records. Order: a heights file (assessor stories or lidar, when we have one), then the FAA obstacle file's measured height for buildings it lists, then a size-based default marked as such; the build report counts each. We don't scrape county assessor sites (their terms forbid it), and lidar waits for a yes to install a LAZ reader on the board. OSM buildings always win: a footprint an OSM building covers is left out. Ground height comes from FlightGear's own terrain (fgelev), as osm2city does, so nothing floats.

## 2026-12-23: OSM 3D scenery from FlightGear's own world build, switched on per preset
For "all models in Eastman and surrounding areas" we use FlightGear's osm2city world build that TerraSync already serves, rather than running osm2city ourselves: it is the same OSM data, it is kept current upstream, it covers every tile you fly over, and building our own needs the Georgia OSM extract and KEZM terrain, which this sandbox can't download. The cost was only that FlightGear ships the layers off. Buildings are cheap (new format); roads, pylons and details are the CPU-heavy kind (FlightGear wiki), so fast keeps buildings only and the others get all five, since realism comes first and the board check shows the frame rate. Random buildings go off under OSM buildings so towns aren't doubled. Not done: generating buildings where OSM has none.

## 2026-12-23: the wildlife sky counts all small birds, not house sparrows alone
Round 1 used one species' census, which is real but left a real airfield's sky empty (board: "i see no birds"). Round 2 uses the continental breeding-bird total (Rosenberg et al. 2019) with an estimated share in the air; the split by habitat is an estimate and marked so in the code. Considered: keep sparrows and raise the slider default (rejected: the number would no longer mean anything). Far flocks step at 5 Hz to keep the cost on the ROCK 5B+ near round 1's.

## 2026-12-23: landing rate is graded against the gear's certification sink rate
The user asked for lessons "integrate with landing rate and fdlas". The earlier rule (no hard-landing limit, because none had been validated) is replaced by one published number per type: the limit descent velocity the landing gear is certified for, 14 CFR 23.473(d) for airplanes (V = 4.4 (W/S)^0.25 ft/s at maximum weight, kept between 7 and 10 ft/s; the same in EASA CS-23) and 14 CFR 27.725(a) for helicopters (13-inch drop, 8.35 ft/s, 501 ft/min). It is computed from each type's published MTOW and wing area in `launcher/fleet-specs/fleet-specs.json`, each with its source. It is a ceiling, not a good landing: the lessons and FDLAS say so, and FDLAS still compares each landing with the pilot's own. Rejected: a softer "good landing" number (no published source gives one for these types), and per-type POH "hard landing" inspection triggers (not public for most of the fleet).

## 2026-12-23: fleet lessons are generated from one specs table
Each airplane's pattern lesson and FDLAS profile is written by `make_fleet_files.py` from `fleet-specs.json`, so a speed or weight changes in one place with its source, and `--check` (contract test) fails when the files are stale. Speeds are graded only where a checklist page was read (MGA Warrior, Archer, Arrow and Seminole checklists, the Angel Aviation Seneca II checklist, a C182S checklist, MGA's tailwheel packet for the Citabria); elsewhere the target is the pilot's own steady speed and the lesson says so. Gear order comes from each model's own flight-model file, not from guesses; tailwheel types grade the touchdown on the mains or the tail wheel, not "main wheels first". The AT-502B and AT-802 use a 1,500 ft pattern (AIM 4-3-3 for large and turbine aircraft). No lesson yet for the Cabri and R44 (the R22 autorotation lesson carries the 27.725 limit).

## 2026-12-23: the radar shows FlightGear's own rain and snow (supersedes 2026-12-17)
The user asked to "fix radar to use real clouds". The 2026-12-17 rule (instructor cells only, never FlightGear's weather) is replaced: by default the radar reads FlightGear's weather each sweep, Advanced Weather's rain and snow effect volumes when it runs, else basic weather's `rain-norm`/`snow-norm` up to the lowest broken or overcast layer. Only precipitation echoes, as on a real X-band weather radar; a cloud with no rain gives nothing. Conversion uses published relations (NWS rain intensity classes, Marshall-Palmer Z-R, ITU-R P.838-3 attenuation); the snow anchors are our estimate and marked so. The add-on still only reads: it changes no weather. Instructor cells remain, marked SIMULATED, and switching between the two is one menu item. FlightGear's own C++ radar echoes are compiled out in 2024.1.7 and its basic-weather cloud positions aren't exposed, so this is the closest real picture available without changing FlightGear.

## 2026-12-23: the E6B reads the sim but never sets it
The flight bag's calculator can fill its boxes from the aircraft (FROM SIM) and every box can be changed by hand; nothing it computes is written back to the aircraft, the route or the radios. Fuel reserve follows 14 CFR 91.151 (30 minutes day VFR, 45 night); density altitude uses the ISA 1976 atmosphere.
## 2026-12-23: the Cabri check stops light on the skids and flies the pedals
The hands-off lift-off couldn't work: with the pedals centred the torque spins any single-rotor helicopter once the skids get light, and with no pilot on the cyclic it can't hover. Light on the skids is a real training exercise and it shows the thing the check is for (which pedal the rotor's torque needs) without leaving the ground. A full hover hold was not chosen: the cloud bench can't fly YASim helicopters off the ground, so it couldn't be tested before the board.

## 2026-12-23: satellite points close to the eye, not out at the visibility
Stars aren't hazed, models are. A point 1 km out is hazed almost not at all and looks the same size. The cost: under a low cloud deck a point close in could draw in front of a cloud it should be behind; the night-sky check runs under a clear sky.
## 2026-12-23: "all map types" means every slot ALS model-combined reads
FlightGear 2024.1 has no PBR (its `model-pbr.eff` is a stub), so the map types are the ALS ones: normal + specular, dirt, gloss/reflection, light, environment, and occlusion through the grain slot (texture 7, mixed toward black). Separate metalness/roughness, height and displacement maps were not made, since nothing in this renderer would read them. Occlusion is baked from the model's own geometry, like the wear, so no outside asset or licence is involved. The paint's base gloss was kept low (reflection-correction -0.15) after the first bench look showed full clear-coat gloss mixing the grey sky cube into white paint.
## 2026-12-23: fgfs-mga's own airport data is always first in the scenery list
A config that sets `FG_SCENERY_DIRS` used to leave `~/.fgfs/fgfs-mga-scenery` out, and the board's KEZM ramp start then fell back to a runway with no word. The folder only holds fgfs-mga's airport files (taxiways, ramp spots, radios), so putting it first in any list is safe; `MGA_SCENERY=""` in the config is the way out. `--ramp` now checks the spot is there and says so when it isn't, since FlightGear's own fallback is silent.

## 2026-12-18: wildlife lives where it lives, at real densities, not around the aircraft
The first version spawned flocks and swarms near the aircraft, mostly ahead of it. The user asked for "real populations not just swarm the plane". Animals now live at fixed places in the world: 250 m cells with seeded sites, occupied by habitat density, so towns have sparrows, forests and the sea none, and a flock is in the same place on the next pass. The house sparrow density is derived from a measured state total (Virginia Bird Atlas, 256,000 breeding birds) split by land cover; no area census was found for midge swarms or hawker dragonflies, so theirs are marked estimates. The test swarm and flock that cross the takeoff path live only in the bench probe (`tests/wildlife-probe/demo.nas`), never in the add-on. The board check therefore shows what's really there: sparrows over Eastman by day, and in December no swarms or splats. Alternative rejected: Georgia's statewide number (not found in a readable source this round).

## 2026-12-18: wildlife steering at 10 steps a second
Running the flock kernel every frame cost about 12 ms of Nasal a frame with 40 birds on the x86 bench. At a fixed 0.1 s step (the kernel allows up to 0.25 s) it is 1 to 3 ms; animals are drawn between steps from their velocity with a fading correction, so there is no lag (a lag would put a struck bird metres ahead of the windshield) and no visible jump.

## 2026-12-18: fleet wear as baked masks in ALS's dirt layer, not repainted liveries
Wear goes into separate masks (soot, grime, chips) that ALS `model-combined` mixes over whatever paint is on, so the MGA N0MGA livery and every other livery wear the same way and nobody has to repaint a livery when the scheme changes. The masks are baked from each model's own geometry (exhaust, breather, step, wing walk, fuel caps, leading edges at their real places), not painted by hand or taken from photos, so there is no outside licence question and a new model only needs a spec. Wrappers (`include=`) instead of edited model files keep the stock FGAddon files and the user's other installers untouched, and `--no-detail` gives the plain model at any time. DDS with DXT and a full mip chain because the board's Panfrost GPU takes S3TC directly (as the compressed photo scenery does) and it cuts GPU memory to about a third of uncompressed 2048 RGBA. Scratches were toned down after the first in-sim look ("don't make it disney world"): hairlines mostly in the normal map, bare primer only for the deeper ones and chips.
## 2026-12-18: career money is game money; the flying stays the sim
Career mode pays and bills in made-up dollars set in one file the user can copy and change (`career-rates.xml`), so it moves you toward the hangar in a week of lessons rather than mirroring real wages. What is real is kept real: pay comes from the existing ACS-graded lessons, rental is a Hobbs meter billed in tenths like a school's, and the Bigfoot photo is judged from the actual view (position, attitude, view offsets, zoom, terrain in the way), so getting the shot means flying low and slow, not a magic button. Nothing in the add-on changes an aircraft or FlightGear's world. Dogfights and competitions come next, built on the same ledger.

## 2026-12-17: KEZM airport data from the Scenery Gateway, shipped as fgfs-mga's own scenery folder
FlightGear 2024.1.7's KEZM is 2013 data with no taxi network. The newer Gateway entry (in FlightGear's own fgdata `next`, GPL) has the taxi routes and ramp spots, so it is converted to FlightGear's ground network rather than drawn by hand. It goes in a separate scenery folder first in the list, so nothing in fgdata or TerraSync is changed and deleting the folder undoes it. Ramp spots are joined to the taxiway with a straight line (16 to 64 m); the Gateway author's taxi lines were not checked against the FAA diagram. The forest tools stay on PR #16 until they are seen in a drawn sim.

## 2026-12-17: checks a non-pilot can do, without changing the lessons
The user flies fixed-wing and is not an instrument or helicopter pilot. Checks that needed a helicopter flown now either run a helper that flies it (Cabri hover, judged by which way the nose swings) or only open the lesson (R22 autorotation); the ILS check starts with the radio tuned. The lessons themselves are unchanged: tuning the localizer stays the pilot's job in the ILS lesson (FAA-S-ACS-8C IR.VI.B.S3), and nothing flies the autorotation for you. The satellite tips are off unless a check turns them on, so a normal flight's sky is as before.

## 2026-12-17: board steps live in their own window, not in FlightGear's launcher
The user wanted the board update and the 2-minute checks inside the launcher so there is nothing to remember. FlightGear's own launcher window only changes with a FlightGear rebuild on the board (the Demos/Test sound patch is still waiting for one), so the steps went into a separate `fgfs-mga board` window, opened from the menu entry's right-click action or `fgfs-mga board`. The update refuses to touch a board copy with its own changes or commits, and backs up everything it replaces; the check list is a data file so each new package adds its checks there.

## 2026-12-17: merge the round through one integration branch, with merge commits
The eight PRs were built side by side off three different `main` heads and touch the same lists (add-ons, docs, installer). They were merged together on `integrate-2026-12-17`, tested there (CI on draft PR #25 and the cloud bench), and `main` moved only after that. Merge commits, not squash, so GitHub marks each PR merged and each can be undone alone with `git revert -m 1`. Launcher version is 1.5.0, the highest of the merged branches. The board flights were not done first: the user asked for the merge, and the board steps stay listed in SYSTEM_STATE.md.

## 2026-12-17: next-gen jet tests judge against published figures only
The second-pass audit found top-speed and takeoff tests that passed against each model's own target. From now on a speed or takeoff test passes or fails only against a figure published by the maker, operator or a named reporter quoting them (kept in `aircraft/next-gen/tools/references.py`); otherwise it is BLOCKED (UNCHARACTERIZED). Band width is half the figure's last published digit or +/-2 %, whichever is larger, fixed before rerunning. Failing aircraft are reported, not changed, in this round (other work packages fix the planes). Alternatives rejected: keeping a fixed +/-0.05 Mach band (too wide for slow aircraft, about +/-22 % for the X-57) and inventing takeoff bands from each model's rotation speed (not source-backed).

## 2026-12-13: land the audit work through pull requests
PRs #12, #13 and #14 were reviewed on audit branches and merged together, rather than committing directly to `main`. PR #14 describes merge as gated on static analysis and hardware/runtime verification.

## 2026-12-13: keep experimental world-scenery work off `main`
Elevation-fusion and resource-scaling documents were reverted from `main` on the same day they landed, so that `main` holds only tested world-scenery code **(inferred from the revert commit messages)**.

## 2026-12-13: fix aircraft with aircraft-specific configuration
PR #15 targets the F-22 startup flip and Archer roll response with per-aircraft configuration (for example disabling automatic startup trim on the F-22) instead of global control gains.

## 2026-12-17: write checklists from the type's handbook, and fail safe on wiring
Seven fleet aircraft ship no checklist, so theirs are written from the operating handbook named in each file (R22 POH Section 4; R182 POH via a club checklist; PA-18-150 Information Manual; Lycoming IO-540 operator's manual for the Zlin). For the 337, Dromader and Ag-Cat no flight manual was available: those files say so and give green-arc wording instead of numbers that couldn't be sourced. Ties name the properties of one version of each model; the board's copies may be newer, so a tie to a missing property is dropped at run time and logged instead of leaving a line stuck amber, or green because a missing switch reads as off.

## 2026-12-17: the student's name goes in the Logbook's callsign field
The Logbook (v2.1.0) records `/sim/multiplay/callsign` with each flight and offers it as a column and a filter; it has no separate pilot field. `fgfs-mga --pilot NAME` sets the callsign rather than patching the Logbook. Trade-off: ATC add-ons say that name and multiplayer shows its first 7 characters; a `--callsign` given by hand still wins.

## 2026-12-17: Demos page closes the launcher before the demo flies
The launcher window is itself an `fgfs` process. Starting a demo beside it would run two FlightGears on the ROCK 5B+, which has frozen the board before, so the Demos page starts `fgfs-mga demo` detached and then quits the launcher. A dry run (`--dry-run`) goes first so a missing jet or carrier add-on is reported in the window instead of failing after it has closed. Inside a running flight (in-app launcher) the page refuses rather than start a second sim.

## 2026-12-17: the sound test checks the system path, not the sim's audio build
`fgfs-mga sound-test` plays a chime through PipeWire/PulseAudio on the output a flight uses, with the flight's routing and codec unmute. It tells apart "speakers or output broken" from "the sim's sound build is silent"; for the second it points to `fgfs-mga aeonwave-test`. It reports a muted or quiet output but does not change the desktop's volume.

## 2026-12-17: launcher additions as a stand-alone patch
The Demos page and Test sound button ship as `flightgear-launcher-demos-sound-test.patch` on top of the big MGA patch, like the carrier-search patch, so the board's already-patched source tree can take them with `patch -p1` and an incremental rebuild.

## 2026-12-17: the cloud test bench matches the board, not main
The bench applies exactly the patches the board runs. A patch that is in the repo but not yet built on the board (today the Demos/Test sound patch) is applied only when `EXTRA_PATCHES` names it, so a green bench run means "works on what the board has", and a package testing a new patch says so.

## 2026-12-17: bench flies through fgfs-mga, the scene is not drawn
Flights start through `launcher/src/fgfs-mga` (never a hand-built `fgfs` command), with a bench config that turns off sound, stick input, sky overlay and TerraSync. The scene is not drawn (`/sim/rendering/draw-mask/*` false), which takes software rendering from about 3 to about 100 frames a second; this is rendering only, scenery still loads and the FDM sits on the same ground. The pattern add-on flies with the aircraft's own controls and starts the engine the normal way; it never sets FDM state or changes the aircraft.

## 2026-12-17: bench scenery is fgdata's
TerraSync's servers and the FGAddon SVN host were not reachable from the sandbox. The bench flies at PHNL (fgdata ships Hawaii and Iceland) and takes the PA28 from SourceForge's snapshot of FGAddon trunk r21935. KEZM needs its tile copied in.
## 2026-12-17: test AeonWave's NEON code against its own C code, on an emulated ARM64
The board's Desktop Commander budget is spent and every NEON bug so far showed up as silence on the board. Each NEON routine the ARM64 build uses is now compared with AeonWave's plain C version on the same input, in a cross build run under qemu; the unfixed upstream build must fail the same test so the test is known to catch the bugs. Fixes stay as patch scripts on a copy of the tree, like the earlier ones, so upstream stays untouched.

## 2026-12-17: Arrow gear horn uses a synthesised tone at the POH beep rate
No free recording of the Piper gear horn was found. The 90 beeps a minute comes from the Piper POH; the 2.9 kHz tone is an assumption (a typical panel piezo horn) and can be swapped for a recording later. The horn follows the FDM's existing `systems/gear/warning-horn`, so the trigger logic stays in one place.
## 2026-12-17: the two-engine strip goes on a new Seminole NXi variant, not on MGA's G500 Seminole
MGA's Seminole G500 stand-in fills the old six-pack hole; there is no room for an engine strip beside it without changing the panel the students actually fly. Piper's current factory Seminole has a G1000 NXi with the engine strip on the MFD, so `seminole-nxi` uses FlightGear's FG1000 PFD and MFD the way that airplane does, and `seminole` stays as it was.

## 2026-12-17: the twin strip takes the stock publisher's place and drops its fuel totalizer
The stock FG1000 publisher sends one engine and its fuel page subtracts engine 0's flow from every tank. The twin publisher sends one record per engine and reads each wing tank's own level, which is what the airplane's senders show. Only one engine feed runs at a time (the stock one is stopped), and the page ignores any one-engine record.

## 2026-12-17: no colour band without a published limit
The strip colours only limits from the engine's published numbers (Lycoming O-360). Manifold pressure, EGT and bus volts have no band, rather than an invented one.

## 2026-12-17: the in-sim radar uses the Python reference's maths and only instructor cells
_Superseded on 2026-12-23: the radar now shows FlightGear's own rain and snow by default (see above); the instructor-cell part still holds._
`mga-wxradar` ports `aircraft/weather/radar.py` line by line and is checked against it gate by gate, so the cockpit picture and the training reference agree. It never turns FlightGear's clouds or `rain-norm` into echoes (same rule as the reference), says SIMULATED on every screen, and is a window, because most MGA trainers have no onboard radar.

## 2026-12-17: Garmin families are layout and capability profiles, not copied screens
G3000-, G2000- and AXIS-style entries in Panel Studio describe what each family does, with the public pages they come from, so a cockpit can be checked (for example AXIS has no onboard radar). No Garmin software, artwork or trade dress is copied, and the FG1000 is not called a real G1000 NXi.

## 2026-12-17: Citabria flight model left as it is
The 115 hp 7ECA model flies within 5 % of AOPA's 7ECA climb, cruise and stall figures on both the board and the cloud bench. A 1997 airframe is not expected to beat a new airplane's book, so no tuning toward the book ("don't make it Disney World").

## 2026-12-17: Cabri G2 as a flight-model overlay on the R22
No Cabri 3D model exists for FlightGear. The R22 airframe with Cabri numbers (rotor, direction of rotation, fenestron, weights, power, fuel) is closer to MGA's helicopter than the plain R22, and keeps the real right-pedal-in-the-hover difference. A real Cabri exterior waits for the scan pipeline. The installer builds from the R22 on the machine instead of shipping a copied R22 file, and writes only two new files.

## 2026-12-17: registration left to each aircraft's own system
The Zlin and the c182s draw their registration from their own menus, so the MGA liveries paint none; a painted N0MGA beside the Zlin's yellow registration model looked like two registrations.

## 2026-12-17: 4x anti-aliasing on by default, property locking left on
Board measurement (2026-11-26, noon): 4x MSAA costs about 1 fps; random trees draw nothing over KEZM's photoscenery. The owner's rule is realism first, then frame rate, so 4x MSAA goes into balanced/training/high, trees and shadows into high only, and all three get switches. `SG_PROPERTY_LOCKING=0` measured about 2 % (2026-11-23) and risks crashes from threads sharing the property tree; not adopted.

## 2026-12-17: satellites run SGP4 in the sim, not precomputed
Positions are computed in Nasal from the elements every frame for the points drawn, so any sim date or time warp near the element epoch works without the launcher knowing the flight's time. SGP4 is the model the TLEs are fitted with; a simpler Kepler orbit would drift kilometres in hours.

## 2026-12-17: satellite points sit inside the visibility
FlightGear left out models past about the visibility on the bench, so a point is placed on the true line of sight at 40 % of the visibility (1 to 30 km). The direction is exact; clouds closer than the point hide it, terrain or cloud beyond it does not.

## 2026-12-17: the high-altitude Earth uses Earthview's globe, not a new one
FlightGear already ships a textured Earth (Earthview). fgfs-mga places it the same way but uses the mean Earth radius for the scale and changes no weather; its own copy of the planet effect keeps Earthview unchanged when someone runs it.

## 2026-12-17: daylight stars left for a SimGear patch
SimGear's stars.cxx decides star brightness from the sun's height only and hands the GPU no magnitudes, so no overlay can show stars by day; it needs a C++ change, which this sky round does not make.

## 2026-12-17: lessons are data files graded on published standards
_Sink rate is graded since 2026-12-23 against the gear's certification limit (see above)._
Each lesson is an XML file with its phases, targets and tolerances, and every graded number carries its source (FAA-S-ACS-6C, AIM 4-3-3, MGA's 2025 Warrior checklist). Where no source gives a number (side drift, centerline offset, sink rate, downwind speed) the value is shown but not graded, or the target is the pilot's own steady value; there is no hard-landing limit, the same rule as FDLAS. A sampled item passes at 90% of the time in tolerance: that share is our setting, so a brief excursion that is corrected at once doesn't fail the item. New lessons (autorotation, cross-country, approaches) are new files plus, where needed, a new lesson type in the engine.

## 2026-12-17: one result schema for the debrief and career mode
Lessons write `mga-lesson-result/1` JSON and a one-line-per-lesson `history.jsonl`. Career mode (pay per graded flight) reads `history.jsonl` or calls `lesson_report.py --json --history`; it never needs FlightGear running. Scores are 0-100 weighted by criterion; "meets-standard" needs every graded item to pass.

## 2026-12-17: lessons read FDLAS's landing numbers instead of duplicating them
When mga-fdlas is loaded, the lesson takes sink rate, bounces, peak g and the nose-first flag from `/sim/fdlas/last-landing` for the same touchdown (within 2 s). Touchdown position, centerline and drift are lesson-specific and measured by the lesson. The two add-ons don't depend on each other.

## 2026-12-17: the pattern lesson follows the runway you take off from
The lesson's home is KEZM, but it starts on whatever runway you roll down and notes it in the result when that isn't the lesson's airport, so a lesson flown elsewhere is still graded instead of refused.
## 2026-12-17: NOAA winds aloft in place of FlightGear's guess (user said yes)
With live weather FlightGear makes the upper winds by turning and scaling the METAR surface wind by fixed amounts per layer. The user said yes (thumbs-up, Dec 17) to replacing that with the National Weather Service winds aloft forecast, although it changes FlightGear's weather rather than an aircraft. Only the aloft winds change, only with live weather on and inside the forecast's own valid window, and a launcher "Winds aloft" choice is left alone; `--no-winds-aloft` gives FlightGear's guess back.

## 2026-12-17: winds aloft fill FlightGear's five aloft entries around the aircraft
FlightGear reads its aloft table once at start, so the number of entries can't grow afterwards. The five entries hold the five forecast levels around the aircraft's altitude and move as it climbs or descends; between two forecast levels FlightGear interpolates linearly, which is how the forecast is read anyway. Stations: the nearest three within 250 nm, inverse distance squared on the wind vector. FlightGear's own rate limit on wind changes (0.5 ft/s per second per component, `Environment/interpolator.xml`) still smooths what the aircraft feels.

## 2026-12-23: the evening sky stays near-black on screen
FlightGear draws the sky with the sun 10 degrees down at a few levels out of 255, with or without the fgfs-mga sky overlay, and measured twilight brightness says that is right for a screen shown at a daylight exposure. Brightening it would show the dark-adapted eye's view, which no other part of the sim does, so the board check's text was corrected instead of the sky.

## Standing rules for this repo
- Test before pushing; never push untested work.
- Fix the aircraft, not FlightGear's world; keep real quirks.
- The generated installer must match its source (`launcher/build.sh`).

## 2026-12-17: FDLAS add-on here, analysis in Open-FOQA
The FlightGear recorder for FDLAS is an add-on in this repo (it runs in FlightGear and installs with `fgfs-mga`). The analysis is the `fdlas` Python package in CosmicIndustries/Open-FOQA. The add-on writes that package's v0.1 telemetry records and keeps only a small live detector for the cockpit monitor.

## 2026-12-17: the FDLAS add-on is read-only and has no hard-landing limit
_The limit part is superseded on 2026-12-23 (gear certification sink rate, see above); read-only still holds._
It never writes aircraft properties (a contract test checks this). Landings are shown as numbers and compared only with the pilot's own landings that session.

## 2026-12-17: Ctrl-L for the landing monitor
Ctrl-K is the checklist; Ctrl-L was free in FlightGear 2020.3's keyboard.xml **(2024.1.7 not checked yet)**.

## 2026-12-17: load mga-fdlas by default
Added to the launcher's default add-on list so every flight is recorded. A `~/.config/fgfs-mga/config` with its own `ADDONS` line overrides the default and needs `mga-fdlas` added by hand.
## 2026-12-17: lesson coach moved from Ctrl-E to Ctrl-D
- Why: the avionics round's flight bag (mga-efb, PR #21) also binds Ctrl-E. Ctrl-D is free in FlightGear 2024.1's keyboard.xml, the generic glider hitch keys (Ctrl-O), and every fgfs-mga add-on on open branches (E flight bag, F mothership, K checklist, L FDLAS, Y weather radar).
- Guard: `test_lessons_contract.py` lists the taken Ctrl keys and fails if another add-on in the tree binds Ctrl-D.
- Rollback: restore `<key n="5">`/Ctrl-E in `launcher/addons/mga-lessons/addon-config.xml` (and the text), or revert the commit.

## 2026-12-17: R22 autorotation lesson
- Numbers come from the R22 POH (Sec. 3, 11 May 2020: 65 KIAS, rotor 97-110%, flare about 40 ft, level about 8 ft; Sec. 2: power-off rotor 90-110%, 459-561 RPM, so 100% = 510 RPM) and FAA-S-ACS-15 (Nov 2023) PH.VI.B: airspeed +/-10 kt, rotor within limits, end within 200 ft of the point. The ACS's 200 ft is applied to the touchdown or the hover.
- The add-on still only reads the aircraft. The pilot takes the power off (key, magnetos or clutch); the lesson sees it through `/engines/engine/clutch-engaged`, the property that couples FlightGear's R22 engine to its rotor.
- Touchdown sink and attitude are shown, not graded (no hard-landing limits, same rule as FDLAS).
- Not done: an R44 lesson. FlightGear's R44 (FGAddon r21935, YASim) uses a 495 RPM rotor where the real R44's 100% is 400 RPM, and its tachometer maps RPM to needle angle, not percent, so its percent scale can't be set without flying it. Its POH numbers are known (70 KIAS, rotor 97-108%).
- The real R22 model can't be flown in the cloud from an in-air start (rotor stopped); its check is the board's 2-minute flight.

## 2026-12-17: Warrior cross-country lesson
- Route KEZM, Cochran (48A), KMCN: MGA's home field to the nearest towered airport over a landmark airport, 39 nm. Cruise 4,500 ft because the course is northwest (91.159, even thousand + 500 above 3,000 AGL).
- ACS PA.VI.A gives the numbers (3 nm, 5 min, 200 ft, 15 deg). The 15 deg is applied to track, not heading, because the lesson doesn't know the wind; the README and the file say so.
- 105 kt planned groundspeed is a planning value for the lesson, not a standard; students are told to copy the file and use their own flight log.
- Checkpoint time is the closest point within 1 nm (or abeam, or landing at the destination), so a perfect flight isn't marked early.

## 2026-12-17: Instrument approach coaching as an ILS lesson
- First approach lesson is the ILS RWY 5 at KMCN: the nearest towered airport to MGA with an ILS, and already the cross-country's destination. Every number is from the FAA chart (ILS or LOC RWY 5, Amdt 4A, 29 OCT 2026); FlightGear's nav data has the same localizer (IMCN 109.50, 3.00 deg).
- Graded on FAA-S-ACS-8C IR.VI.B.S9 and S12, as written: worst needle deflection 3/4 scale (not a time share, because the ACS says "no more than"), altitude +/-100 where the glideslope is met, airspeed +/-10 kt. "Desired airspeed" is the pilot's own, so the target is the median of what they flew in that segment.
- The lesson reads the nav radio and never tunes it: tuning and identifying is part of the task (S3), and the add-on stays read-only. The radio needs avionics power, as in the real aeroplane; the test driver turns the c172p's switches on.
- Landing or going missed at the DA depends on what the pilot sees (S13), which the lesson can't judge, so it's reported, not graded.
- Coach order: localizer, then glideslope, then speed, quiet within 1/4 scale.
- Fixed while testing: the coach's correction sentences started with a lower-case letter after a full stop ("... high. lower the nose"); they're capitalized now in every lesson.

## 2026-12-17: Panel Trainer on its own
- A `--page` option for Panel Studio (`trainer`, `garmin` and the other pages) and an `fgfs-mga trainer [garmin]` command open Panel Trainer by itself (the Dec 7 design package's "independently launchable module"). It reuses Panel Studio's window and pages instead of a second app, so there is one Panel Trainer to keep up to date.
- First held back because opening the QML needs PySide6. The user said yes (Dec 17) to installing PySide6 on the cloud computer only, nothing on the board; tested there with PySide6 6.8.3 (inside Panel Studio's `>=6.6,<6.9`).
- `fgfs-mga trainer` only runs Panel Studio's own `run.sh`. If Panel Studio's `.venv` is missing it says to run `./install.sh` there and installs nothing, because installs on the board wait for the user.
- Opening Panel Trainer first showed one QML error: the attitude-indicator canvas painted before layout with a negative size. Fixed in the canvas (size floored at 0, paint skipped at 0) rather than hidden; navigating to the page normally never showed it.

## 2026-12-17: avionics round 2 — what was built and what was left out
- Order by what the user will fly: G1000 NXi (MGA Archer TX), GTN 650/750 (MGA Arrow, MGA systems packet), ag swath guidance lightbar (every ag operator uses GPS guidance; Air Tractor's own avionics sheet lists GTN 6XX/7XX, GTX 335/345, GTR 225, GMA 345). G500/G5 and the stock Bendix/King and Collins radios were already in the sim.
- Left out for now: Avidyne, Dynon, Aspen (not in MGA's fleet or an Air Tractor; MGA lists Aspen only as an Arrow backup option), G3X Touch and G600 TXi as separate units (TXi behaviour is close to the NXi PFD), the real NXi/GTN software (Garmin's; the Microsoft mirror licence restricts its code to MSFS).
- "Actual NXi": FlightGear's FG1000 is the original G1000. The NXi additions Garmin lists were checked one by one; built: HSI map (MAP/HSI > LAYOUT > HSI MAP, as in the NXi Cockpit Reference Guide 190-02178-03), runway distance remaining, COM station name. Not built: VSD terrain profile, procedure preview, charts, animated NEXRAD, coupled visual approach, SurfaceWatch, Flight Stream.
- Keys: none. Ctrl-Q was the last free Ctrl key and career mode (mga-career, 2026-12-18) took it with Ctrl-O, so the lightbar's A/B is a button on the bar and a menu item, and the GTN opens from its menu.
- Swath widths (AT-502B 65 ft, AT-802 80 ft, others 50-70 ft) are starting points, not book figures; the pilot sets the job's width.

## 2026-12-23: FlightGear's random objects off whenever OSM buildings are drawn
Random objects are FlightGear's made-up buildings by land class (apartment blocks and offices on Urban, farm sheds on crops). With real buildings from OpenStreetMap, Microsoft, lidar and the FAA they stood among real houses as 8 storey towers. Kept to real data ("whatever is real ... is a yes", "dont make it disney world"). Trade-off: where OpenStreetMap has few buildings, far from the 15 km fill, the land looks emptier. `--no-osm` keeps the preset's own setting.

## 2026-12-24: trees and the MGA campus drawn from the USGS lidar
Trees: one per crown top the lidar measured, as FlightGear TREE_LISTs (billboards, FlightGear's lightest tree), not random vegetation or made-up density. FlightGear sizes a TREE_LIST by material, so heights snap to the nearest of five material sizes (10 to 25 m); an exact per-tree height would need a model per tree. The area, not the density, scales with hardware (fast 1.5, balanced 3, high 6, up to 15 km by setting), so every tree drawn is a real one. Campus: shape and heights from the lidar, place from the FEMA/ORNL structures record; colours plain because no photo was free to use, rather than guessed textures. Draft PR #16's far-forest tools don't do trees up close, so they aren't used here.

## 2026-12-31: KEZM's radio list leaves out Atlanta Approach
Red Griffin ATC treats an airport's approach/departure rows as that airport's own controller and refuses landings from pilots who called the tower directly. At Heart of Georgia (a part-time Class D tower) VFR pattern and arrival traffic talks to the tower; Atlanta Approach is the en-route radar facility. We leave the two Atlanta rows out of our KEZM entry (data on our side, `LEAVE_OUT_ROWS`) rather than change Red Griffin's code, so the tower handles the arrival as the real one does. Tested on the bench before and after. Real tower hours (Mon-Thu 0700-1800, Fri 0800-1200 local; CTAF otherwise) are recorded but not modelled: Red Griffin has no closed-tower mode.

## 2026-12-31: part-time towers close on their real hours
Red Griffin ATC has no closed-tower mode, so its tower answered at KEZM at any hour. The owner's rule is to take the real option: add-on mga-tower-hours holds the published hours (KEZM Mon-Thu 0700-1800, Fri 0800-1200 local) and, while a tower is closed, answers Red Griffin calls on its frequencies with the CTAF note and keeps Red Griffin quiet there. It wraps Red Griffin's functions at run time instead of editing its files, so a Red Griffin update replaces nothing of ours; if its function names change, the add-on just stops wrapping (the log says "follows tower hours" only when it did). Time comes from the sim clock, not the wall clock, so a flight started at another time gets that time's tower. Holidays are left out because the published data doesn't list them.
