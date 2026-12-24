# mga-efb: flight bag (Ctrl-E)

A tablet window with the pages a pilot keeps on an iPad, read from FlightGear's own data:

| Page | What it shows |
|---|---|
| NEAREST | Airports within 50 NM, nearest first, with bearing, distance and elevation. Tap one for AIRPORT. |
| AIRPORT | Runways (length, width, true heading) and frequencies. Defaults to the route's departure or the nearest. |
| NAV LOG | The route in the Route Manager: course, leg and total distance, time and fuel at your ground speed and fuel flow now. |
| WEATHER | The METAR the sim uses (it says whether it is a downloaded report or the sim's own setting) and wind, temperature, QNH and visibility where you are. |
| AIRCRAFT | Fuel per tank and total, gross weight and CG from the flight model (with a reminder that its datum may differ from the POH). |
| TIMER | A stopwatch, and lift-off, landing and air time from the wheels. |
| E6B | A flight calculator in three parts (below). |

## E6B (from 1.1.0)
- **WIND + FUEL**: true course, TAS, wind direction and speed give heading, wind correction angle, ground speed,
  headwind and crosswind; distance and fuel flow give time and fuel, plus the 14 CFR 91.151 reserve (30 minutes
  by day, 45 by night; tap to switch).
- **DENSITY ALT + RUNWAY**: pressure altitude from field elevation and altimeter setting, density altitude from
  pressure altitude and OAT (ISA 1976), and TAS from CAS.
- **THIS AIRCRAFT**: the type's book speeds (Vy, Vx, Vmc, final) with their source, gross weight against MTOW,
  and the landing gear's design sink rate (14 CFR 23.473(d) or 27.725), from `data/fleet-specs.xml`.
- **FROM SIM** fills the boxes from the aircraft now (track or route leg, TAS, wind, OAT, altimeter, fuel flow,
  distance left on the route). Every box has steppers, so it works as a plain E6B on the ground too.
  Before takeoff (from 1.1.1) the plane isn't moving, so its airspeed and fuel flow are 0: FROM SIM then puts the
  book 75% cruise speed and fuel flow from `data/fleet-specs.xml` there (Warrior, Archer, Arrow, Seminole), and the
  course from the flight plan's first leg, else the runway you started on, else the heading. A line at the
  bottom says where each value came from; a box you change with the steppers says "set by hand". A plane with no
  book cruise speed gets TAS 0 and "Set a true airspeed", not the crosswind warning.

It only reads: it never changes the flight plan, the radios or the aircraft. Nothing is downloaded; charts and
PDF documents are not in it yet. Inspired by what MSFS tablets such as Sky4Sim offer; no code or artwork from
them (they only work in MSFS). `/sim/mga-efb/toggle` opens and closes it from outside (instructor panel, httpd).

Tested 2026-12-17 in the cloud (FlightGear 2020.3.18): all six pages drawn with a PHNL-PHNY route, in a C172P
and in the Seminole NXi. Not yet run on the ROCK 5B+.
