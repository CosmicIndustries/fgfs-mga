# mga-airstart

A flight that FlightGear starts in the air (`--in-air`) begins with the engine running, not stopped.

**Why:** FlightGear's in-air start asks JSBSim to start the engines, but many aircraft reset their own
systems to cold and dark when the flight model starts. FGAddon's PA28 (the MGA Warrior) sets the
magnetos and mixture to 0 in `systems.ENG.init()`, so the board's in-air checks glided down with the
engine stopped and the Logbook add-on logged "crash detected" (board, Dec 24, at 127 s and 174 s).

**What it does** (nothing on the ground), a second after the flight model starts:
1. Runs the aircraft's own ready-for-takeoff panel state if it has one (`acconfig.takeoff`, as the
   PA28 does), or else sets mixture, magnetos, fuel pump and the master switches the aircraft has
   and asks JSBSim to start the engines (`/fdm/jsbsim/propulsion/set-running`).
2. Once the engine runs, sets cruise throttle (FlightGear's trim throttle when its start-up trim
   passed, else `/sim/mga-airstart/throttle`, default 0.75) and the level-flight elevator trim
   measured for the aircraft (PA28-161-160: 0.18). It sets the throttle again if the aircraft's own
   script sets idle after it.
3. Twelve seconds in, starts any engine that still isn't running, and logs the result.

JSBSim's own trim (`/fdm/jsbsim/simulation/do_simple_trim`) is not used: when it fails it throws and
FlightGear stops (cloud bench, FlightGear 2024.1.7).

**Measured on the cloud bench** (FlightGear 2024.1.7, Warrior, 1500 ft, 100 kt, throttle 0.75):
elevator trim 0.15 climbed about 130 fpm at 94 kt, 0.25 sank about 350 fpm at 110 kt; at 0.18 the
plane held 1,500 ft within about 150 ft at 94 to 111 kt over two minutes, the swing dying down,
engine at about 2,260 rpm. Before the add-on: engine stopped, about 700 fpm down, on the ground in
about two minutes.

**Settings:** `/sim/mga-airstart/enabled=0` turns it off; `/sim/mga-airstart/throttle` and
`/sim/mga-airstart/elevator-trim` override the values above. Results: `/sim/mga-airstart/state`,
`how`, `throttle`, `trim`, `engines-running`.

GPL-2.0-or-later, Cosmic Industries LLC.
