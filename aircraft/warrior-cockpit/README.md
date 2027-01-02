# Warrior cockpit and walkaround items (2026-12-31)

The owner walked the Warrior's checklist from the ramp to takeoff and listed what didn't work: breakers and the
stall horn check, belts, seat backs, the cabin door, the light switches, cockpit lighting, the pitot and static
drains and the storm window, checklist lines with nothing behind them, a hard-to-read panel, a ramp start with
chocks and tie-downs, and frost that never forms. This package adds the real PA-28 items behind those lines to
the FGAddon PA28 (all PA-28 variants share the files), and ties them to the mga-checklist lines.

Install: the Board window's Update runs it (step 4e). By hand:

```
python3 -I aircraft/warrior-cockpit/patch_warrior.py install            # ~/.fgfs/Aircraft/PA28
python3 -I aircraft/warrior-cockpit/patch_warrior.py check
python3 -I aircraft/warrior-cockpit/patch_warrior.py undo               # back to the files before
```

Backups go to `~/cosmic-fleet/backups/warrior-cockpit-<time>/`, outside the aircraft folder. A new version of
this package undoes the old one first.

## In the airplane

- **Hover names** on the switch panel, levers, knobs, breakers, doors, trim, fuel selector and primer. The
  Warrior II has no taxi, logo or formation lights: its anti-collision switches are ANTI COLL FIN (the beacon on
  the fin) and ANTI COLL WING (the strobes). Cockpit lighting is the panel lights dimmer on the switch panel.
  The dimmer knob on the main panel does nothing in this FlightGear model, and its name says so.
- **PA28 menu > Utilities > Walkaround and cabin**: wheel chocks, three tie-downs, pitot and static drains
  (water is found after rain or with the dew point within 1 C), the stall warning vane on the left wing, frost
  scraping, tow bar, the seat belt around the control wheel, seat belts and harness, seat backs, storm window,
  the cabin door's top latch. The things done outside are refused while the engine runs or in the air.
- **Seat belt around the control wheel** (how a PA-28 without a gust lock is secured): the yoke stays aft with
  the ailerons level whatever the stick does, in the flight control system (`Systems/pa28-fcs.xml`).
- **Chocks and tie-downs** hold the main wheels through the brake summers. On a ramp start (`fgfs-mga --ramp`,
  FlightGear's `--parkpos`) they are in place and drawn: yellow chocks at both main wheels, a rope under each
  wing and the tail. Tie-downs only go on at a parking spot of the airport's ground network (the ramp, where
  the rings are); chocks go on anywhere on the ground (1.2.0, the owner: "keep it real"). KEZM lists tiedowns (FAA airport record on AirNav, checked 2026-12-31). Click a chock or a
  rope to pull or untie it. With the engine over 1,500 rpm and anything still on, a tip says so once.
- **Stall warning**: the horn already needed the master switch; lifting the vane by hand now sounds it too.
- **Circuit breakers**: the Warrior's breakers are push-to-reset, so a click only moves one that has popped.
  "Circuit breakers: check" goes green when all are in.
- **Cabin door**: click the door to open or close it, then latch it. An unlatched door pops ajar now and then
  above 65 kt, as PA-28 doors do.
- **Frost and fog**: the windshield and the side windows each have a temperature, pulled toward the outside air
  (faster with airspeed, a few degrees colder under a clear, calm night sky) and toward the cabin air. Cabin heat
  warms the cabin with the engine running; the defroster sends that air onto the windshield. Frost forms on glass
  below 0 C and below the dew point, fog inside below the cabin's dew point (air plus breath). On the ground the
  station's METAR reading is used, because FlightGear eases a new METAR in over minutes.
- **Checks that remember**: annunciator test, stall warning, controls free and correct (full travel in all six
  directions), brakes (applied while rolling), cockpit lighting, transponder ON or ALT.

## Landing gear that breaks (1.1.0, 2027-01-01)

The owner found that pushing the Warrior nose-first into the ground ("lawn darting") bounced it back up with
no damage. The cause: the stock nose and main struts never break, so at a 1,300 fpm nose-first hit the nose
strut's damping alone pushes up with about 20,000 lb and throws the nose up; with the stick neutral the plane
climbed back to 130 ft (standalone JSBSim, below). The stock damage model only reacts when the nose, a wing tip
or the tail itself touches, which a strut that never gives way prevents.

- `Systems/mga-gear-limits.xml` (loaded by both PA28 FDM files): a leg breaks when it meets the ground faster than
  1.5 times the certified limit descent velocity. 14 CFR 23.473(d) gives V = 4.4 (W/S)^0.25 ft/s, 8.46 ft/s
  (508 fpm) at the Warrior II's 2,325 lb and 170 ft2; 23.727 says the gear must still hold at 1.2 V; 23.303's
  factor of safety is 1.5. So 12.7 ft/s (761 fpm) at that leg. The real breaking speed isn't published; this is
  the certified floor, so a real Warrior may break sooner or later.
- `Systems/pa28-ground-reactions.xml`: the nose and main struts keep their stock spring and damping (same formula
  as JSBSim's, written as a `strut_force`), and carry no load once broken. Below the limit every landing ends
  exactly as the stock one does, firm ones with their bounce.
- `Nasal/mga-cockpit.nas`: a broken leg is taken away and a red line says which, how fast it hit and the
  certified figure. A broken nose gear is marked the way the stock damage does (nose damaged, engine contact
  gone), so the stock engine system stops the engine: the propeller struck the ground. PA28 > Utilities >
  Repair Aircraft clears it, and holds the gear safe for 4 s because the stock repair drops the plane back on its
  wheels from about 5 ft.

The in-air start's "Trim Results ... Failed" lines are FlightGear's own start-up trim, which runs when the flight
data model starts, before anything starts the engine, so the throttle can't hold speed. It is expected;
mga-airstart then sets the measured throttle and trim (see launcher/addons/mga-airstart).

The stock damage messages ("Your nose gear was damaged!") now show once until Repair Aircraft; the stock file
printed them on every touch, ten times in one board crash (1.2.0, `Nasal/crash-stress.nas`).

## Panel in daylight, cabin lights, underglow, parked starts (1.3.0, 2027-01-01)

- **Daylight panel**: the stock "wood" finish (A/C Config) draws near black in the glareshield's shade (6 of 255 at
  noon on the bench; "white" 84), because the sim exposes the cockpit for the view outside. A fill that follows the
  daylight stands in for your eyes adjusting: none with the sun below the horizon, full with it 10 degrees up, 0.5 on
  wood and leather, 0.025 on white (`Models/PA28-161-160.xml`, `/sim/mga-cockpit/daylight-fill`). Wood reads 16,
  white 90. The glareshield lip shares the texture and lifts too.
- **Cabin lights** (Walkaround and cabin, main bus): red LED map light with a dimmer, through the stock residual
  ambience (`Systems/libraries.xml`), so it only shows in the dark; EL-wire pinstripe along the underside of the
  glareshield lip, following its arch (`Models/mga-cabin/elwire.*`, sampled from the PA28 model every 2 cm; 1.3.1:
  1.3.0's straight strips hung in the air below the arch and crossed the gauges from the pilot's seat), red, amber,
  aqua or violet, off by default.
- **Underglow** (off by default, for fun): on with the nav lights, brighter on each strobe flash, "nav" (red left,
  green right) or one colour. A glow drawn on the ground under the belly, which works with FlightGear's dynamic
  lighting off (its default), plus four point lights for anyone who turns dynamic lighting on
  (`Models/mga-cabin/underglow.*`). Other pilots in multiplayer see none of this unless they run this package.
- **Parked starts**: on the ground, engine off and off every runway (FlightGear's runway list), the plane starts
  parked like the ramp: chocks in, control wheel secured, preflight items to do, belts off; tie-downs only on a
  parking spot. Runway and air starts are unchanged.

## Not done in this round

- **Wing frost**: no frost is drawn on the wings and it has no effect on lift yet.
- **Seat belts, seat backs, storm window** have a state and checklist ties but nothing drawn.
- The chock and rope placement (wing ring 3.4 m out, an estimate) is checked by numbers on the bench, not by eye.

## Tests

- `tests/test_patch_warrior.py`: install, install again (no change), check, undo to the same bytes, refusal of an
  unknown source.
- `tests/bench-warrior-cockpit.sh ground|frost|shot` on the cloud bench (`tests/bench/`, FG_TAG 2024.1.8):
  ground 25 of 25 (with the tie-down and chock rules since 1.2.0) plus every checklist tie found; frost 3 of 3 on a calm, clear -3 C dawn.
- `tests/gear_impact.py PATCHED_PA28 [STOCK_PA28]` (needs `pip install jsbsim`): ten landings and lawn darts in
  standalone JSBSim. Patched: 10 of 10, and the seven below the limit end exactly as the stock aircraft; the stock
  aircraft fails all three lawn darts (nothing breaks; hands off it climbs back to 45 ft).
- `tests/bench-warrior-cockpit.sh dart`: in FlightGear 2024.1.8, in the air over the runway, engine running, nose
  pushed in (1,526 fpm, 25 degrees nose down): gear broke, rose 3.9 ft at most, engine stopped, slid to a stop,
  Repair Aircraft put every leg back without breaking it again. 11 of 11.
- `tests/bench-warrior-cockpit.sh panel` (noon, pilot's seat; `PANEL_TEXTURE=wood|white|leather`,
  `TIMEOFDAY=midnight CABIN_LIGHTS=1` for the cabin lights) with `tests/panel_light.py SHOT.png` for the numbers;
  `glow`: midnight, outside, underglow with nav lights and strobes. Ground: 32 of 32 since 1.3.0.
- Board checks `warrior-cockpit-ramp`, `warrior-lawn-dart`, `warrior-panel-daylight`, `warrior-cabin-lights`,
  `warrior-taxiway-start`.
