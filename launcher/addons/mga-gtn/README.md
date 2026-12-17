# mga-gtn: GPS nav/com that works like a GTN 650/750

MGA's Arrows fly with a Garmin GTN 650/750 (MGA Arrow systems packet). FlightGear has no GTN, and Garmin's
software and artwork can't be used, so this is an independent design that does the same jobs with
FlightGear's own radios, GPS and route manager. Click the screen where you'd touch the real one.

- **Open**: GTN menu > Show / hide. GTN 750 size (tall, default) or GTN 650 size (short) from the same menu.
- **Top strip**: COM1 and NAV1, active (green) and standby (cyan). Click a standby to type a frequency;
  click `<->` to swap. The COM1 station's airport and type show when FlightGear knows them.
- **HOME**: MAP, FLIGHT PLAN, DIRECT-TO, NEAREST, and CDI: GPS / VLOC (FlightGear's NAV1 `slaved-to-gps`).
- **MAP**: heading-up moving map (airports, VORs, NDBs, fixes, the route, own ship), range - and + (1 to 80 nm).
- **FLIGHT PLAN**: the route manager's legs; the active leg in magenta; click a leg to fly to it.
- **DIRECT-TO**: type an airport, VOR, NDB or fix; ACTIVATE sends FlightGear's GPS direct to it (the nearest
  one with that identifier).
- **NEAREST**: airports within 50 nm, nearest first; click one to go direct.

Not done (yet): approaches and procedures, user waypoints, terrain, traffic and weather pages, COM2/NAV2,
audio panel, a 3D screen in the panel (it is a window). `/sim/mga-gtn/` holds the page, model, last
Direct-To and messages for tests. It is a training aid, not Garmin software.
