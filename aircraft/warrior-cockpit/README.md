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
  wing and the tail. KEZM lists tiedowns (FAA airport record on AirNav, checked 2026-12-31). Click a chock or a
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

## Not done in this round

- **Wing frost**: no frost is drawn on the wings and it has no effect on lift yet.
- **Panel readability**: the cloud bench draws far too slowly (well under 1 fps on llvmpipe) to judge the
  panel's brightness, so nothing was changed on a guess. The board check asks for a daylight screenshot.
- **Seat belts, seat backs, storm window** have a state and checklist ties but nothing drawn.
- The chock and rope placement (wing ring 3.4 m out, an estimate) is checked by numbers on the bench, not by eye.

## Tests

- `tests/test_patch_warrior.py`: install, install again (no change), check, undo to the same bytes, refusal of an
  unknown source.
- `tests/bench-warrior-cockpit.sh ground|frost|shot` on the cloud bench (`tests/bench/`, FG_TAG 2024.1.8):
  ground 21 of 21 plus every checklist tie found; frost 3 of 3 on a calm, clear -3 C dawn.
- Board check `warrior-cockpit-ramp`.
