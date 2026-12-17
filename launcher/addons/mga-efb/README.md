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

It only reads: it never changes the flight plan, the radios or the aircraft. Nothing is downloaded; charts and
PDF documents are not in it yet. Inspired by what MSFS tablets such as Sky4Sim offer; no code or artwork from
them (they only work in MSFS). `/sim/mga-efb/toggle` opens and closes it from outside (instructor panel, httpd).

Tested 2026-12-17 in the cloud (FlightGear 2020.3.18): all six pages drawn with a PHNL-PHNY route, in a C172P
and in the Seminole NXi. Not yet run on the ROCK 5B+.
