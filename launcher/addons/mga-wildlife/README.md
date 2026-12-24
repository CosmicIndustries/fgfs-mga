# mga-wildlife

Birds, midge swarms, dragonflies, white-tailed deer, coyotes and frogs around your aircraft in FlightGear
2024.1.x, with insect splats on the windshield and the real fences around the field. Loaded by default by `fgfs-mga` (add-on `mga-wildlife`). Nothing in the aircraft, its
FDM or FlightGear's world is changed.

## In the sim

Animals live at fixed places in the world at the density their habitat holds, whether or not you fly
past. The world is cut into 250 m cells with fixed sites drawn from each cell's position, so a flock is
in the same place every time you come back. Only the ones within reach are flown (small birds 500 m,
swarms 300 m, dragonflies 200 m; a small bird is under a pixel past 400 m); the rest stay as numbers.

- **Small birds** (drawn with the house sparrow model; `sparrow` in properties and code): about 40 per
  km2 in the air over farmland, open ground and forest (above the treetops), 60 over towns and scrub,
  50 over wetland, a few over open water and runway pavement. Derived from Rosenberg et al. 2019
  (Science 366:120-124): about 7.2 billion breeding birds in the US and Canada, about 400 per km2 of
  land, with an estimate that a small bird is in the air about a tenth of daylight; the split by
  habitat is an estimate. Round 1 counted house sparrows alone (Virginia Bird Atlas, about 2.5 per
  km2), which left the sky near KEZM empty on the board. Flocks of about 6 from April to July and 7 or
  8 from August to March keep to a small home range (150 m), 2 to 25 m up (above the pines in forest),
  out from about civil dawn to just after sunset, fewer in strong wind, rain and hard frost; at dusk
  flocks go to roost, never in front of you. They fly in the real wind, keep together with the ambient
  flock rules, and try to get out of your way inside about 40 m. That distance doesn't grow with your
  speed, so at takeoff and approach speeds many can't (as found for real birds and vehicles: DeVault et
  al. 2015). Up to 48 are flown at once; flocks more than 200 m from you are stepped 5 times a second
  instead of 10 to keep the frame-rate cost down.
- **Midge swarms**: columns of small insects holding station 1 to 6 m up, most over marsh and water's
  edge, then grass; mostly at dusk and dawn, only in light wind (they break up above about 3 to 4 m/s),
  only when it's warm enough (none below 6 C), few in winter. A December evening at KEZM at 10 C has
  almost none: that is the real answer, not a bug. Each speck is 4 mm, so you see a swarm only from a
  few tens of metres.
- **Common hawker dragonflies** on warm days (above about 15 C), patrolling beats, most over wetland and
  water, into early twilight.
- **Splats**: flying through a swarm puts insects on the windshield (the windshield's share of the
  hits, by its area, for the length of your path inside the swarm); small insects in warm evening air
  add a few more even with no swarm in sight, fewer the higher you are. They stay until you clean the
  windshield on the ground with the aircraft stopped (Wildlife > Clean windshield). They show in the
  cockpit view and move with your head.
- **White-tailed deer** (`Nasal/ground.nas`): about 7.5 per km2, the south-eastern Coastal Plain average
  of 19.5 per square mile (Jones Center at Ichauway), spread as 9 in forest and scrub, 6 in open and wet
  ground, under 1 in town; small groups of 1 to 4, out in the open most at dawn and dusk, some at night,
  few at midday. They graze (head down), walk, and notice a moving aircraft 200 to 500 m off; they
  stare, then run at up to 13 m/s with the white tail up, at 20 to 60% of the distance where they first
  noticed you (a median of 40% for deer facing vehicles, whatever the speed: Blackwell, Seamans and
  DeVault 2014, PLOS ONE 9:e109988). Most run away from your path; about one in five bolts across it.
  About 3 in 10 are antlered bucks (Georgia bucks carry antlers until January to March).
- **Coyotes**: about 0.5 per km2 (one per square mile; UGA Warnell 2025), alone or in pairs, mostly at
  night and twilight; they trot and stop, and run at up to 15 m/s.
- **Southern leopard frogs**: on wet ground and ditches on mild nights (above about 7 to 14 C), breeding
  in winter in the South; they sit, and hop away when you come within about 8 m. You only see them up
  close (an 8 cm frog is gone past 40 m).
  The three only live where they really do: none in Hawaii or outside the Americas, frogs only in the
  south-eastern US (rough range boxes).
- **Fences**: the real ones only, from OpenStreetMap (`launcher/src/fgfs-mga-fences`, fetched live each
  launch within 5 km of the start; the saved copy when no server answers, and the window says so). A
  fence is drawn where OpenStreetMap maps one and nowhere else. Chain-link, metal, mesh, palisade and
  walls 2.4 m (8 ft) or taller keep deer out (FAA wildlife guidance asks 10 to 12 ft; a frightened deer
  sometimes clears an 8 ft fence); 1.2 m or taller keep coyotes out; wire, barbed wire, electric, wood and
  rail farm fences are jumped or slipped through. Gates are gaps. With no height tag the usual height for
  the type is assumed (chain-link 2.4 m, the FAA perimeter spec of 7 ft fabric and barbed wire).
- **Strikes**: a bird or dragonfly that meets the aircraft is recorded (below) and leaves the sky. A deer
  or coyote in your path on the ground roll, takeoff or landing (below about 8 m) is recorded the same
  way, with `last/ground` set and where it hit (propeller and nose gear, a main gear, a wing).
  This add-on does no damage; a strike model reads the record.

Wildlife menu: on/off, bird, insect and ground-animal sliders (1 = the real numbers, the default; 0 = none), live
counts, nearest bird and nearest deer or coyote, fences, Test flock and Test deer buttons, Clean windshield. Nothing is kept while you are more than 800 m above the ground. The
flock rules run 10 times a second, not every frame; on the cloud bench that is about 1 to 3 ms of
Nasal a frame with 30 to 40 birds near you. Check the frame rate on the ROCK 5B+ with the Board
window's wildlife check.

## Properties

| Property | What |
| --- | --- |
| `/sim/mga-wildlife/enabled`, `bird-density`, `bug-density` (0..1), `announce-strikes` | settings |
| `/sim/mga-wildlife/aircraft-radius-m` | contact half-span (default 5.5, a PA-28); the contact volume is that wide and a third as tall |
| `/sim/mga-wildlife/count/{sparrow,swarm,dragonfly}` | how many are near you |
| `/sim/mga-wildlife/activity/{sparrow,midge-swarm,dragonfly}` | 0..1 activity now, times the slider |
| `/sim/mga-wildlife/habitat/{built,open,scrub,wet,forest,water,barren,unknown}` | sparrow sites within reach by habitat |
| `/sim/mga-wildlife/update-ms` | Nasal time the add-on takes a frame (smoothed) |
| `/sim/mga-wildlife/budget-exceeded` | frames the flock kernel failed closed on a work budget (should stay 0) |
| `/sim/mga-wildlife/strike/count`, `strike/signal` | strikes this flight; `signal` changes on each strike |
| `/sim/mga-wildlife/strike/last/{species,common-name,mass-kg,relative-speed-mps,kinetic-energy-j,location,time-sec,agl-m,ias-kt}` | the last strike; location is nose, windshield, left-wing, right-wing or fuselage |
| `/sim/mga-wildlife/insects/{hits-total,windshield-total,swarms-crossed}` | insects hit |
| `/sim/mga-wildlife/splats/count` | splats on the windshield |

A strike model listens to `strike/signal` and reads `strike/last/*`.

## How it works

| File | What |
| --- | --- |
| `Nasal/kernel.nas` | the ambient flock kernel, a line-for-line port of `aircraft/wildlife/ambient.py`, and the swept-sphere contact time of `impact.py` |
| `Nasal/activity.nas` | when each animal is about (sun elevation, wind, rain, temperature, month) and the habitat class of a scenery material |
| `Nasal/wildlife.nas` | world populations (cells, sites, densities), goal steering, contacts, wing beats, drawing |
| `Nasal/splats.nas` | windshield splats on a screen overlay |
| `Models/` | built by `tools/build_models.py` from `aircraft/wildlife/models` |

Populations: each 250 m cell has a fixed number of candidate sites per animal, placed and numbered from
a seed made from the cell's position. A site's habitat comes from the scenery under it (geodinfo, a few
a step). It is occupied when its fixed draw is under density x cell area / group size / sites per cell,
times the activity now and the slider, so the same sites fill first every time and empty first as
the light goes.

Motion: every animal is an ambient agent: bounded acceleration, airspeed and turn rate, air-relative
flight in FlightGear's wind, position integrated from velocity, 0.05 s steps. The flock rules come from
the kernel; wandering, the height band, staying near home, escaping the aircraft and the ground floor are
added accelerations held to the same limit. Work budgets fail the frame closed, as in `ambient.py`.

Models: `tools/build_models.py` writes AC3D copies that load upright and nose-first in FlightGear (the
sources are written z-up and x-forward, but SimGear reads AC3D as y-up and FlightGear models face -x;
loaded as they are, both would fly on their sides and backwards), shortens the sparrow to a sparrow's
length (the source is 0.257 m long; a house sparrow is about 0.15 m), and makes one model per slot so
each bird flaps on its own. Rerun it after changing a source model.

## Evidence

Measured or derived from measurements: the breeding-bird total (Rosenberg et al. 2019, above; the
share in the air and the split by habitat are estimates), sparrow mass 24.6 g and takeoff wingbeat
22.4 Hz, dragonfly 36 Hz and its wing phases (`aircraft/wildlife/species-profiles.json`).
ENGINEERING ESTIMATES, marked in the code: midge swarm and dragonfly densities (no area census found),
flock sizes, home range, speeds,
accelerations and turn rates (the species registry deliberately has no flight envelope), activity
curves, swarm sizes, windshield and frontal areas, the small-insect rate. The wing beats run at their real rates; at a 30 fps
frame rate they alias, as they would on a 30 fps video.

## Tests

```bash
python3 launcher/addons/mga-wildlife/tests/test_contract.py
SIMGEAR_PREFIX=~/fgbench/prefix-openal FG_ROOT=~/fgbench/fgdata_2024_1 bash launcher/addons/mga-wildlife/tests/test_nasal.sh
bash launcher/addons/mga-wildlife/tests/bench-flight.sh     # on the cloud bench, about 8 minutes
```

`test_nasal.sh` runs the Nasal kernel with SimGear's interpreter and requires the same numbers as
`ambient.py` and `impact.py` (12 agents, 40 steps, two species, wind, energy running out), and checks
the activity curves and habitat classes. The bench flight flies the Warrior's pattern with the
`wildlife-probe` test add-on, which also puts one test swarm on the takeoff path and one flock across
it (the add-on itself never places animals around you), and which
checks from the rendered positions that no animal goes faster than its limit plus the wind, changes speed
faster than its acceleration limit, or goes below the ground, and that splats and insect hits happen.
It also puts three test deer beside the runway 450 m ahead (they must notice the takeoff roll and run)
and one that never notices on the centreline 380 m ahead (the strike record must be written).
`python3 launcher/tools/tests/test_fences.py` checks the fence reader on a made-up OpenStreetMap answer.

The deer and coyote are Quaternius' "Ultimate Animated Animal Pack" (CC0 1.0,
https://quaternius.com/packs/ultimateanimatedanimals.html): does from its Deer, bucks from its Stag (a red-deer
style rack, the nearest the pack has to a white-tailed buck), the coyote from its Wolf scaled to a coyote's
0.6 m shoulder and coloured buff-grey. FlightGear can't play their rigged animations, so
`tools/quaternius_models.py --src DIR` poses each animation at a few moments (idle; a 9-frame eating loop;
8-frame walk and gallop; 6-frame jump) and stores every pose as its own object; `Nasal/ground.nas` picks the
frame from what the animal is doing and how fast it moves, and the deer's coat goes from grey-brown in winter
to reddish in summer by month. The glTF sources are not in the repository, the baked models are (about 10 MB
and 3.5 MB). The pack has no frog, so the frog is still made in `tools/ground_models.py`. See Models/CREDITS.md.

## Not in this add-on

Strike damage, windshield cracks, prop damage and ingestion (the strike package); flyable sparrow and
dragonfly (JSBSim); other species (the only meshes so far are the sparrow and the dragonfly: hawks,
vultures, starlings, swallows, bats and moths need models first); species-calibrated flight forces.
