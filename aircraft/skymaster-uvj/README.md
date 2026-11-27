# Skymaster UVJ: a universal joint in the tail booms

Invention and concept: Cosmic Industries LLC. Built on the ROCK 5B+, 2026-11-26.

A separate FlightGear aircraft, `Cessna337-UVJ`: the Cessna 337 Skymaster with a two-axis
universal (UV) joint in each tail boom, so the whole tail can swing sideways (fishtailing)
or pitch (back-flip moments). It sits beside the stock Cessna337 package (FGAddon, GPL)
and reuses its cockpit, sounds and systems. No stock file is changed.

## Fly it

    bash aircraft/skymaster-uvj/install.sh      # builds from the stock Cessna337 and adds the new files
    fgfs-mga Cessna337-UVJ                       # any preset works, e.g. fgfs-mga Cessna337-UVJ fast
    bash aircraft/skymaster-uvj/install.sh --undo   # removes only what install.sh added

The joint starts **locked**. Keys:

| Key | What it does |
|---|---|
| `u` | lock / unlock. Locking drives the joint to centre; the pins drop in below 0.3 deg and the plane is then the stock 337 again |
| `q` / `e` | swing the tail left / right, 10% (2 deg) per press, hold to repeat |
| `r` / `f` | pitch the tail up (nose up, back-flip way) / down, 10% per press |
| `R` | centre both joint commands |
| `U` | couple the joint to the controls: pedals drive joint yaw, yoke drives joint pitch |

Each press shows the joint command on screen. For a stick axis, bind it to
`/controls/uvjoint/yaw-cmd-norm` or `/controls/uvjoint/pitch-cmd-norm` (-1..1) in
`fgfs-mga controls gui`. In coupled mode full yoke gives half the pitch range
(`/controls/uvjoint/couple-pitch-gain`, default 0.5), because the joint has about twice
the pitch authority of the whole elevator. Raise it for more.

Limits: yaw +/-20 deg, tail up 20 deg, tail down 15 deg in the air and 5 deg with any wheel
on the ground. Actuators move 60 deg/s.

## Where the joint is, and why

At model x = 2.20 m (just aft of the wing trailing edge), on each boom's centreline
(y = +/-1.525 m, z = 0.55 m).

- Forward of that the boom runs through the wing and carries the wing-to-boom loads, so
  the first place a boom can swing freely is just behind the trailing edge.
- It gives the longest arm to the tail: 2.9 m to the stabiliser, 3.3 m to the fins.
- The rear propeller disc is 0.65 m behind the joint. At 20 deg of yaw the inner boom
  moves 0.22 m toward it, leaving about 0.25 m to the prop tip.

How the two joints move together:

- **Yaw:** both booms swing the same way, as a parallelogram. The fins (rigid on the booms)
  yaw with them; the horizontal tail slides sideways (up to 1.0 m at 20 deg) and stays
  square to the airflow. A real build needs vertical hinge pins where the stabiliser
  meets each fin.
- **Pitch:** both booms pitch about one common axis, so the whole tail rotates as a unit.

## How it is modelled

- `src/Systems/uvjoint.xml` (JSBSim): command, limits, ground limit, actuators, lock, and
  the tail aerodynamics. The stock flight model has its tail lumped into its coefficients,
  so the joint adds only the *change* it causes: the tail's local angle of attack (and the
  fins' local sideslip) shifts by the joint angle, through lift curves that stall near
  15 deg; the extra lift and drag act on the tail arms (15.5 ft and 14.9 ft), the fin side
  force also rolls the plane because the fins sit above the CG, the tail swinging through
  the air is damped (swing rate x arm / airspeed), and swinging the tail mass pushes back on
  the fuselage (inertia from the joint station: 290 slug ft2 at 2.2 m). With the joint locked
  every addition is exactly zero.
- The joint station is a setting: `uvjoint/joint-x-m` in the flight model (default 2.20), and
  `UVJ_JOINT_X=4.4 bash install.sh` builds the 3D model split at that station.
- `src/build_uvj.py` makes the flight model (stock + the joint), the exterior model (stock +
  joint animations) and a copy of the 3D model with each boom split at the joint, so only
  the aft part moves.
- Outputs for instruments or logging: `/fdm/jsbsim/uvjoint/` `yaw-deg`, `pitch-deg`,
  `locked`, `pitch-hinge-moment-lbft`, `yaw-hinge-moment-lbft`.

## Test results (2026-11-26, ROCK 5B+)

**Ground-attitude test** (`tests/ground_test_uvj.py`, `tests/results/`): the plane pitched
nose-up about the main wheels with the joint deflected.

| Joint | Tail booms first scrape at |
|---|---|
| locked (stock) | 16 deg nose-up |
| 5 deg tail down | 14 deg (clear to 12) |
| 8 deg tail down | 12 deg (clear to 10) |
| 15 deg tail down | 8 deg |
| 20 deg tail up, or 20 deg yaw | the tail stays clear; the rear fuselage touches at 16 deg as on the stock 337 |

So tail-down is limited to 5 deg on the ground; normal lift-off is 8 to 10 deg.

**Offline JSBSim flights** (`tests/run_tests.py`, standalone JSBSim from the FlightGear
build; level flight held for 20 s, then released hands-off):

- **Locked = stock:** same doublets on the stock 337 and the locked UVJ gave identical
  altitude, attitude and speed over 70 s (largest difference 0.000000).
- **Fishtail works.** At about 140 kt, +/-10 deg joint at 0.5 Hz: yaw rate +/-7 deg/s,
  sideslip +/-3 deg. +/-20 deg: yaw rate +/-12 deg/s, sideslip +/-5.5 deg, +/-0.5 g sideways.
  With wings held level the roll stays within 2.5 deg; hands-off it rolls up to 10 deg and
  wanders 14 deg off heading. It costs about 550 ft over a minute of fishtailing (drag).
  Joint yaw load: up to 13,700 lb-ft at 20 deg.
- **Back flip: not achieved.** No run completed 360 deg of pitch:
  - Full joint snapped in at 150 or 180 kt pitches about 30% faster than full yoke
    (90 vs 71 deg/s), but drives the wing past stall (36 deg alpha, 60 deg with yoke too),
    tops out at 60 to 73 deg of rotation and mushes back down. Every snap pull, joint or
    yoke, passes 3.9 g, which trips the 337's over-g failure (a crash in FlightGear).
  - Flown like a loop (hold 3.5 g, never past 12 deg alpha) the joint and the elevator
    both get about 200 deg round from 150 to 180 kt. From 210 kt the joint gets 283 deg
    (inverted and past the top) and the elevator 266 deg, then both run out of airspeed
    (16 to 50 kt) on the back side. The joint version stayed under the g limit; the
    elevator one tripped it on the initial pull.
  - The limit is energy (two 210 hp engines, 3,300 to 4,000 lb), not pitch authority. The
    joint gives plenty of authority: a 10 deg tail-up step for 3 s at 120 kt took the nose
    to 72 deg up.
- **FlightGear** (`tests/fg_insim.py`): loads as `Cessna337-UVJ` with no errors from the
  new files; starts locked; keys `u` + 5x `e` gave 10.0 deg of yaw; full commands gave
  20.0 deg yaw and 20.0 deg tail up; tail down stopped at 5.0 deg on the ground; relocking
  returned both to 0 with the pins in. The tail visibly swings and pitches about the joint.
  An in-air FlightGear run flown by a scripted test pilot over telnet was not usable (the
  script's corrections over the network were too slow and it lost control before the
  joint was used), so the flight numbers above come from the offline runs of the same
  flight model.

## Where along the boom should the joint go? (joint-position sweep)

`tests/sweep_joint.py` flew the same manoeuvres with the joint at five stations
(`tests/results/joint-position-sweep.txt`): fishtail 20 deg at 0.5 Hz and 10 deg at 1 Hz at
about 140 kt, and a 10 deg tail-up step for 2 s at 120 kt.

| Joint at x | Swung inertia | Yaw rate, 20 deg fishtail | Pitch rate, 10 deg step | Yaw hinge load | Pitch hinge load | Tail slides sideways at 20 deg |
|---|---|---|---|---|---|---|
| 2.2 m (behind wing) | 290 slug ft2 | 12.1 deg/s | 46.9 deg/s | 13,400 lb-ft | 10,300 lb-ft | 1.00 m |
| 2.8 m | 179 | 12.3 | 47.3 | 10,800 | 7,800 | 0.79 m |
| 3.4 m | 97 | 12.4 | 47.6 | 8,300 | 5,500 | 0.59 m |
| 4.0 m | 41 | 12.4 | 47.7 | 5,800 | 3,400 | 0.38 m |
| 4.4 m (just ahead of the stabiliser) | 18 | 12.4 | 47.7 | 4,100 | 2,100 | 0.25 m |

- The control effect hardly changes with station: what turns the plane is the angle of the
  tail surfaces, and their arm to the CG is the same wherever the joint is. The aft joints
  are even 2 to 5% quicker, because less boom swings through the air.
- Everything that costs weight and risk falls fast as the joint moves aft: hinge loads drop
  to about a third (yaw) and a fifth (pitch), the swung inertia to 1/16, the reaction kick
  into the fuselage from 2,700 to 200 lb-ft, and the sideways slide of the tail to a quarter.
- Ground clearance also improves: with 5 deg tail-down at a 10 deg rotation the tail skid
  clears by 0.23 m at 2.2 m and 0.42 m at 4.4 m. With 15 deg tail-down it hits the ground at
  2.2 m and 2.8 m and clears from 3.4 m aft.
- At 2.2 m the swinging boom passes 0.24 m from the rear prop tip at 20 deg yaw; from 2.8 m
  aft there is no change from the stock 0.46 m.

So the best station in this model is the farthest aft that still leaves room for the joint
hardware, about 4.4 m, just ahead of the stabiliser and fins. At that point the "boom joint"
works like an all-moving tail on a short stub.

## Known gaps

- The stock 337 flight model is an early (ALPHA) coefficient model: nothing past about
  25 deg alpha, and no real spin or tumble, is trustworthy. A true flip test needs a better
  high-alpha model.
- The tail-strike contact points in the flight model don't move with the joint; the
  ground limit stands in for that.
- The tail mass (about 60 kg of boom and surfaces) is assumed; moving it does not shift the
  CG in the sim (about 2 cm). The structure is rigid: no boom flex, flutter or joint play.
- No cockpit indicator for the joint yet (the on-screen message shows the command), no
  actuator sound, and other multiplayer pilots see the tail centred.
