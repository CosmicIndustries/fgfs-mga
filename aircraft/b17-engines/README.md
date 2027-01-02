# B-17 engines, turbos and propellers (b17-engines 1.0.0, 2027-01-02)

The owner found FlightGear's B-17 (FGAddon `B-17`, r22056, BARANGER Emmanuel, GPL-2.0) with no engine levers in
the cockpit, propellers with no governor that couldn't feather, a `}` key that started all four engines at once,
and an in-air start at 25,000 ft that sank about 5,000 ft in two minutes. This package gives it the B-17G's power
plant: four Wright R-1820-97 Cyclones with General Electric turbosuperchargers, Hamilton Standard Hydromatic
propellers with governors and full feathering, per-engine throttle, propeller and mixture levers, the electronic
turbo boost dial, and the inertia-starter start from the checklist. No guns, bombs or combat in it.

Install: the Board window's Update runs it (step 4f). By hand:

```
python3 -I aircraft/b17-engines/patch_b17.py install     # finds the B-17 under ~/.fgfs/Aircraft
python3 -I aircraft/b17-engines/patch_b17.py check
python3 -I aircraft/b17-engines/patch_b17.py undo        # back to the stock files
```

Backups go to `~/cosmic-fleet/backups/b17-engines-<time>/`. If FlightGear's launcher updates the B-17, it puts the
stock files back: run Update (or `install`) again.

## Why it sank

The stock YASim file has no `turbo-mul`, so YASim treated the engines as unsupercharged: at 25,000 ft the air is
37% as dense, about 395 hp an engine. Its props were fixed pitch (min-rpm and max-rpm commented out), rated
1,000 hp at 2,200 rpm on a 0.479 reduction. Two more things came to light on the cloud bench:

- **In-air start runaway (stock too).** YASim starts every engine at 0.01 rad/s, even in the air, and its
  windmilling torque grows as 1/rpm, so the first frame flings the propellers to 20,000 to 60,000 rpm and their
  thrust throws the aircraft to 400 to 1,300 kt for a few seconds. The stock B-17 did it too (20,800 rpm and 400
  kt a second after a 25,000 ft start). The Nasal holds the propellers at zero thrust and coarse pitch until they
  are back under 2,700 rpm (1 to 6 s), only at an in-air start.
- **YASim's solver and geared propellers.** `PropEngine::stabilize` (the solver) reads `min-rpm` and `max-rpm`
  as engine rpm, `PropEngine::integrate` (in flight) as propeller rpm. With the real 16:9 reduction the solver
  ran the engines at 1,406 rpm, solved far too little drag, and the B-17 flew 300 kt climbing at 25,000 ft. So
  the reduction is folded into an equivalent propeller on the engine shaft (gear-ratio 1, radius 1.765 m x
  0.5625 = 0.993 m, moment 155 x 0.5625): the same tip speed, advance ratio, thrust and engine-side torque as
  the real 11 ft 7 in propeller at every rpm. Not patched in FlightGear: the aircraft is fixed, not the sim.

## In the airplane

- **Pedestal** (new model on the stock pedestal): four propeller levers on the ridge, forward of the stock cowl
  flap knobs; four throttles on the aft hump; the turbo boost dial on the hump's aft face; four red feathering
  buttons on the pilot's side of the hump; four red mixture levers on the copilot's side face. Drag or scroll to
  move them; hover for their names. The layout is the B-17's in kind, not a measured copy of the real quadrant.
  The real feathering buttons are on the pilot's instrument panel; the FGAddon panel has no free place, so they
  sit on the pedestal, in the pilot's view.
- **Boeing B17 > Engines** window: ignition, booster pumps, primer, START (energize) and MESH switches (the
  copilot's panel, not modelled in 3D), the levers as sliders, feathering buttons, the turbo dial, and rpm,
  manifold pressure and fuel flow per engine.
- **Throttles**: FlightGear's usual keys and axes. **Propeller levers**: governor from 1,150 rpm (back) to
  2,500 rpm (forward); FlightGear's propeller keys move them. **Mixture**: IDLE CUT-OFF, AUTO-LEAN, AUTO-RICH; an
  automatic carburettor, so the fuel follows the air. No fuel without fuel pressure: the booster pump, or the
  engine-driven pump over 400 rpm.
- **Turbo boost dial** (one for all four, as on the B-17G): 0 is waste gates open; 8 is takeoff, 46 in with the
  throttles open; 9 and 10 are the red emergency range (about 48 and 50 in). The regulators hold the set
  manifold pressure as you climb, up to the turbos' limit. With no electrical power the waste gates stay where
  they were.
- **Start** (the B-17F amplified checklist and the 303rd BG engine SOP): cowl flaps open, turbos off, mixture
  IDLE CUT-OFF, throttle cracked, ignition both, booster pump on; START (energize, FlightGear's `s` key) about
  30 s; then keep START held and push MESH ("Hold the start switch on as you push the mesh switch on"), and prime
  once the engine turns over, not before (the SOP warns that priming a still engine can lock it with liquid);
  mixture to AUTO-RICH as it fires, or it stops when the primer charge is burned. MESH alone cranks on the
  flywheel's stored energy for a few seconds. Below 150 rpm the spark comes from the booster coil, live only while
  MESH is on.
- **The copilot's start** (`}`, or the menu): the copilot runs that checklist for you, engine 1, 2, 3, 4, at the
  checklist's pace (about 75 s an engine, about 5 minutes for four on the bench), and the shutdown (30 s at 1,200 rpm, then IDLE CUT-OFF). The stock
  instant autostart is gone; nothing starts an engine faster than the real sequence.
- **Feathering**: press the button and the electric pump drives the blades to full feather in about 10 s; the
  button pops out. Press again while it runs to stop it. To unfeather, hold the button (or tick "Unfeather
  (hold)") with the blades feathered and let go at 800 rpm; the governor takes over. Two pumps at once gets a
  caution (one at a time except in an emergency: the battery load).
- **In-air starts** (`--in-air`) begin in climb trim: engines running, AUTO-RICH, 2,300 rpm, turbo dial 6, elevator
  trim -0.04 (level near 150 kt).

## Numbers and sources

| Item | Value in the model | Source |
|---|---|---|
| Takeoff / military | 1,200 hp, 2,500 rpm, 46 in; 1,199 hp at 46 in at sea level in YASim | 303rd BG engine SOP ("always use 2500 RPM's and auto-rich", turbos "exactly 45"); WW2 bomber operations (redline 46.0 in for 5 min, 41.5 continuous); Aero Vintage: -97 takeoff 1,200 hp |
| Normal rated | about 1,000 hp at 2,300 rpm and 41.5 in to 25,000 ft (933 hp at 25,000 ft in YASim) | Aero Vintage: -97 normal 1,000 hp at 25,000 ft |
| War emergency | dial 10, 50 in, about 1,270 hp (book 1,380) | Aero Vintage; AirPages B-17G notes: 2 minutes |
| Engine | 1,823 cu in, 6.45:1, 1,184 lb | Wright R-1820 data |
| Turbos | `turbo-mul` 4.2: 46 in to 25,000 ft, 42.7 at 27,000, 37.3 at 30,000 (about 1.7 in per 1,000 ft) | AirPages B-17G notes: reduce about 1.5 in per 1,000 ft above the critical altitude; military rating to 25,000 ft |
| Turbo dial | 0 to 10, 8 = takeoff, 9 and 10 red emergency | Enginehistory, turbosupercharger control systems (B-17's boost selector) |
| Props | Hamilton Standard Hydromatic, 11 ft 7 in, constant speed, full feathering | 486th BG B-17G specifications |
| Reduction | 16:9 (0.5625) | Aero Vintage: 1.78:1 |
| Governor low end | 1,150 rpm | B-17F amplified checklist: prop exercise at 1,500 rpm drops 300 to 400 rpm |
| Unfeathering | hold to 800 rpm | B-17E questionnaire |
| Auto-rich / auto-lean fuel | 1.40 and 1.15 times YASim's ideal (0.62 and 0.50 lb/hp/h) | 486th BG cruise table: 83% auto-rich 413 gph, 63% auto-lean 253 gph (four engines) |
| Cruise solve | 287 mph TAS (249 kt) at 25,000 ft, military power, crew 2,000 lb, bombs 6,000 lb, fuel 75% | Sally B technical data (287 mph at 25,000 ft) |

**Estimates** (no source found; DECISIONS.md): feathering 10 s and unfeathering 8 s of pump travel; flywheel
time constant 10 s (about 95% in the checklist's 30 s) and about 3 s of cranking; booster coil below 150 rpm;
primer charge 4 s of priming; war emergency pressure 50 in at dial 10; crew weight spread nose to tail at x 2.4 m;
in-air trim -0.04. YASim has no intercooler, so 46 in at 25,000 ft gives about 1,090 hp, 9% under the rating;
the cruise solve at 25,000 ft absorbs that, so speeds low down may be a few percent high.

**Not changed** (airframe, out of this task): the stock approach solve (73 kt at 8 degrees) gives a stall near
60 kt, well under a real B-17's; the YASim "possible convergence problem" warning was in the stock file too.

Sources: 303rd BG engine SOP (303rdbg.com/sop-engine.html) and takeoff SOP (sop-takeoff.html: climb 150 mph IAS
at 400 fpm); AirPages B-17G pilot's notes, Turbo-superchargers (airpages.ru/eng/mn/b17_18.shtml); Aircraft
Engine Historical Society, Turbosupercharger Control Systems and WWII Bomber Operational Considerations
(enginehistory.org); Aero Vintage Books, "Superchargers, Engines, and the B-17" (2024); Hangar Thirteen
transcriptions of the B-17F Amplified Check List and the B-17E Questionnaire (hangarthirteen.org); 486th BG
Association B-17G specifications (486th.org); Sally B technical data (sallyb.org.uk); Wikipedia, Wright R-1820.

## Tests

`tests/b17-bench-test.sh` on the cloud bench (FlightGear 2024.1.8, the FGAddon B-17 through fgfs-mga):

- `unit`: install, check, second install (no change), an unknown file refused, undo back to stock byte for byte;
  XML; Nasal syntax; the YASim solution.
- `controls`: levers, dial and the waste gates holding with no power.
- `start` (17 checks): no fire without primer and booster pump; fires on the primer and stops with the mixture
  left in IDLE CUT-OFF; the copilot's start, 1 to 4 (265 s on the bench); idle 1,226 rpm after the warm-up;
  prop exercise drop 371 rpm (check list 300 to 400); magneto drop 80 rpm at 28 in; takeoff power 46 in and
  2,490 rpm; dial 0 gives no boost; the copilot's shutdown.
- `airstart`: 2 minutes hands off from an in-air start at 25,000 ft: 2 ft from the start (stock: about -5,000).
- `perf25`: level at 25,000 ft on military power 251 kt TAS (book 249) and on max continuous 228 kt (book 228.5,
  263 mph), MP held.
- `feather`: feathered in 11.7 s, winds down to 59 rpm (YASim's engine friction sets the pace, so it takes about
  40 s; a real one stops sooner), unfeathered to 800 rpm, back on the governor at 2,099 rpm.
- `ceiling`: 110 fpm at 33,600 ft, measured as energy (height plus speed) through the phugoid: a service ceiling
  of about 34,000 ft (book 35,600; the weight on the bench isn't the book's).
- `climb`: 1,000 to 20,000 ft in 31.7 min at 2,300 rpm, 41.5 in and 135 mph IAS (book: sea level to 20,000 ft
  in 37 min).
- `look`: cockpit pictures of the pedestal (drawing on).

Run one scenario at a time: two FlightGear runs share the bench's home and spoil each other's results. Ground
scenarios draw the terrain (with it masked off FlightGear holds the flight model on the ground).

Tools: `tools/make_fdm.py` (the YASim file from the stock one), `tools/make_controls.py` (the pedestal model and
the Engines window).
