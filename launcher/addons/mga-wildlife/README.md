# mga-wildlife

Birds, turkey and black vultures, midge swarms, dragonflies, white-tailed deer, coyotes, wild turkeys, feral hogs,
eastern cottontails and frogs around your aircraft, and dolphins and whales at sea off the Georgia coast and around
the carrier starts, in FlightGear
2024.1.x, with insect splats on the windshield and the real fences around the field. Loaded by default by `fgfs-mga` (add-on `mga-wildlife`). Nothing in the aircraft, its
FDM or FlightGear's world is changed.

## In the sim

Animals live at fixed places in the world at the density their habitat holds, whether or not you fly
past. The world is cut into 250 m cells with fixed sites drawn from each cell's position, so a flock is
in the same place every time you come back. Only the ones within reach are flown (small birds 500 m,
swarms 300 m, dragonflies 200 m; a small bird is under a pixel past 400 m); the rest stay as numbers.

- **Which small birds** (colour swaps on one bird model): in Georgia each flock is one of the state's 15
  commonest songbirds, picked by its share of Partners in Flight's Georgia breeding estimates (2020, from the
  Breeding Bird Survey 2006-2015): blue-gray gnatcatcher 14 million, northern cardinal 7.8, eastern towhee 4.4,
  indigo bunting 3.2, Carolina wren, chipping sparrow, blue grosbeak, northern mockingbird, white-eyed vireo,
  pine warbler, eastern bluebird, blue jay, brown-headed cowbird, northern parula and eastern phoebe (1.0); the
  other 63 songbirds PIF counts there (15.7 million together) fly as a plain brown "small songbird". Each is
  coloured on the back, head, breast, throat and wings (males and females where they differ; the colours are
  estimates from field-guide descriptions), drawn at the cube root of its mass against a house sparrow's (masses
  from EltonTraits, after Dunning 2008), and a strike names it with its own mass. Gnatcatchers, indigo buntings,
  blue grosbeaks, white-eyed vireos and northern parulas are summer visitors (month shares an estimate); winter
  visitors aren't drawn yet (PIF counts breeding birds only). Outside Georgia every flock is the plain brown
  small songbird until that place's counts are loaded.
- **Small birds** (one bird model; `sparrow` in properties and code): about 40 per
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
  Deer, coyotes and frogs only live where they really do: none in Hawaii or outside the Americas, frogs only in the
  south-eastern US (rough range boxes).
- **Turkey vultures and black vultures** (`Nasal/soaring.nas`), the two vultures over Eastman and FAA's 8th and
  4th most hazardous wildlife to aircraft: on the wing at midday 0.80 turkey vultures and 0.43 black vultures
  per km2 (Florida's transect counts: Stolen 2000, Florida Field Naturalist 28:173), in groups averaging 1.7
  and 2.3. Turkey vultures keep low (42% under 50 m, 41% 50 to 250 m, 17% higher), black vultures high (9%,
  33%, 58%). They soar only when there is lift: from about 12 degrees of sun up, best above 30, not in rain or
  low cloud, fewer in strong wind; more turkey vultures in winter. Each group circles in a thermal 40 to 75 m
  across, climbs about 1 m/s to the top of its band, glides off 600 to 1500 m at about 10 m/s sinking 1 m/s,
  and circles again. Turkey vultures rock with their wings in a 15 degree V and flap a few beats every
  minute or two; black vultures hold their wings flat and flap in quick bursts. Both dive and turn away
  from an aircraft closing inside 80 m, often too late. Range: none in Hawaii; turkey vultures 55 S to 52
  N, black vultures 45 S to 41 N in the Americas. Drawn to 3.5 km (a 1.7 m wingspan is about a pixel there).
- **Wild turkeys**: 250,000 to 300,000 in Georgia (NWTF), about 1.8 per km2; 3 in open ground, 2 to 2.5 in
  forest and scrub. Flocks of 4 to 15 feed by day and roost at night. They notice a moving aircraft 80 to
  200 m off and run at up to 10 m/s; about 4 in 10 flush and fly low (up to about 12 m, about 13 m/s) for 10
  to 20 s, then glide down. Flock sizes, flush share and flight are estimates.
- **Feral hogs**: in every Georgia county; 200,000 to 600,000 in the state (UGA Extension, 2020), 1.3 to 4.0
  per km2; the middle, 2.7 per km2, is used: 3.2 in forest and scrub, 4 on wet ground, 2 in open ground,
  almost none in town (that split is an estimate). Sounders of 3 to 12, mostly black, some brown or grizzled grey
  (the mix is an estimate), out mostly at night and twilight, more on cool days. They root with their
  heads down and run at up to 13 m/s. Range: the US Southeast and South-west (a rough box from the APHIS
  feral swine map) and every main Hawaiian island.
- **Eastern cottontails**: the commonest rabbit in Georgia, in every county, out mostly from dusk till dawn,
  home ranges of 4 to 13 acres (Georgia DNR rabbit fact sheet); 175 reported strikes with US civil aircraft
  1990-2020 (FAA/USDA "Wildlife Strikes to Civil Aircraft"). Densities of
  0.46 to 8.09 per acre have been estimated (Chapman and Litvaitis 2003, cited in USDA APHIS's 2019 Delaware
  mammal EA; 8 per acre is a local, island or enclosure top, US Forest Service FEIS); Georgia's numbers have
  fallen since the 1960s (GA DNR), so the low end, 0.46 per acre (114 per km2), is used for open and brushy
  ground, half that in towns and a quarter in closed forest (that split is an estimate). Only the ones within
  about 320 m are kept. They sit tight and watch, then dart off in a zigzag at up to about 8 m/s for a few
  seconds (speed, zigzag and flush distance are estimates). Range: eastern North America to Central America.
- **What you can do about it**: in twilight or dark, an animal inside your landing light's beam (30 degrees
  either side of the nose, 600 m) notices you up to 1.6 times farther off, so it runs sooner, and bolts
  across your path half as often (aircraft lights lengthened detection and flight distances and turned
  escapes away from the path in Canada geese: Lunn et al. 2025; the size of the effect for deer is an
  estimate). A run-up or takeoff power alerts animals even while you stand still, and startles the ones
  within 60 to 150 m into running (estimate). A low pass works as it does for real: animals that see you
  coming close enough run. Turn the light on and give them a run-up before you roll.
- **Holidays** (the user's Easter eggs, by the sim's local date): on December 24 the first deer of every
  herd has a glowing red nose (it goes with mga-seasons' red nose and its switch, Seasons > Red nose on /
  off); on Thanksgiving (the fourth Thursday of November) every wild turkey wears a pilgrim hat and is
  pardoned: a turkey in your path that day is not a strike, and a tip says so. On Western Easter Sunday,
  with mga-seasons' Holiday moon set to Denominational (Easter is a holy day; the default,
  Non-denominational, and Holiday moon off show none), six giant painted eggs (0.9 m) sit in the grass 30 to 45 m out from the
  edge of the runway nearest you, with a cottontail by each where cottontails live.
  `/sim/mga-wildlife/easter-eggs = 0` turns them off. On Christmas Eve and Christmas Day (December 24 and
  25) Rudolph, nose glowing, leads eight reindeer in four pairs pulling Santa's plane, a classic generic
  two-seat high-wing taildragger (engine off, propeller parked) with Santa at the controls (`Nasal/santa.nas`,
  model `tools/santa_models.py`). About every 4 minutes the team comes in from 1.5 km off to one side and
  crosses 400 m ahead of where you will be and 60 m above you (150 m above the ground at least), then flies
  on out of sight, at 78 kt (fast enough for the plane to fly); nothing about it hits the aircraft. The
  Wildlife window's Test Santa's plane button sends one pass on any day; `/sim/mga-wildlife/santa = 0` turns
  the passes off. Rudolph's nose follows Seasons > Red nose on / off. Plane nav lights glow at night.
- **Fences**: the real ones only, from OpenStreetMap (`launcher/src/fgfs-mga-fences`, fetched live each
  launch within 5 km of the start; the saved copy when no server answers, and the window says so). A
  fence is drawn where OpenStreetMap maps one and nowhere else. Chain-link, metal, mesh, palisade and
  walls 2.4 m (8 ft) or taller keep deer out (FAA wildlife guidance asks 10 to 12 ft; a frightened deer
  sometimes clears an 8 ft fence); 1.2 m or taller keep coyotes out; wire, barbed wire, electric, wood and
  rail farm fences are jumped or slipped through. Gates are gaps. With no height tag the usual height for
  the type is assumed (chain-link 2.4 m, the FAA perimeter spec of 7 ft fabric and barbed wire).
- **Sea life** (`Nasal/marine.nas`): dolphins and whales only where measured counts place them, each zone
  with its source in the file. Tamanend's bottlenose dolphins along the South Carolina and Georgia coast,
  shore to about 30 km out: 0.6 per km2 (NOAA stock assessment 2024: 9,121 from Little River Inlet to the
  Georgia/Florida line, most under 20 m deep; the area is an estimate). In the sounds and rivers around
  Brunswick and St. Simons: 1 per km2 (NOAA 2014: 194 counted in the northern half of the Southern Georgia
  Estuarine System; the water area is an estimate). North Atlantic right whales off Georgia and north-east
  Florida from November 15 to April 15 only, about a third as mother and calf (NOAA: 129 different whales
  there in the 2025-26 season, about 380 in all; 0.0013 per km2 at the peak is an estimate, so one is a rare
  sight). Offshore bottlenose dolphins at least 40 km out from the Carolinas to New England, for the
  Western Atlantic carrier area: 0.15 per km2 (NOAA 2023: 64,587; area an estimate). Humpback whales round
  the main Hawaiian Islands within 10 km of land, December to April, most in February and March (NOAA
  2022: 11,278 at the 2020 peak; the density and month shares are estimates). Elsewhere, carrier areas
  included, nothing is drawn: no counts are loaded for them yet. You see an animal coming up to breathe:
  dolphins roll up 2 to 4 times and stay down 15 to 40 s; whales show their backs and blow 3 to 6 times,
  then dive for 5 to 15 minutes, tail up on the last breath (timings are estimates of the usual
  patterns). Passing low and close (at or below 182 m and within 250 m, where Patenaude et al. 2002 found
  most reactions) makes an animal that is up go down early, about 3 times in 4. A tip gives the real
  approach rules when you are inside them: 500 yards (460 m) for right whales (50 CFR 224.103(c)), 1,000 ft
  (305 m) for humpbacks in Hawaii (50 CFR 216.19). Sea animals are never struck. Not drawn: sharks, fish
  and manta rays, which are seldom seen from an aircraft and have no counts to place them by. Models:
  Quaternius' Animated Fish Pack (CC0); the whale is coloured per species.
- **Strikes**: a bird or dragonfly that meets the aircraft is recorded (below) and leaves the sky. A deer
  or coyote in your path on the ground roll, takeoff or landing (below about 8 m) is recorded the same
  way, with `last/ground` set and where it hit (propeller and nose gear, a main gear, a wing).
  This add-on does no damage; a strike model reads the record.

Wildlife menu: on/off, bird, insect and ground-animal sliders (1 = the real numbers, the default; 0 = none), live
counts (vultures, hogs and turkeys too), nearest bird, nearest vulture and nearest animal on the ground, fences,
Test flock, Test deer, Test vultures, Test hogs, turkeys, rabbits and Test sea life buttons, Clean windshield. Nothing is kept while you are more than 800 m above the ground. The
flock rules run 10 times a second, not every frame; on the cloud bench that is about 1 to 3 ms of
Nasal a frame with 30 to 40 birds near you. Check the frame rate on the ROCK 5B+ with the Board
window's wildlife check.

## Properties

| Property | What |
| --- | --- |
| `/sim/mga-wildlife/enabled`, `bird-density`, `bug-density` (0..1), `announce-strikes` | settings |
| `/sim/mga-wildlife/aircraft-radius-m` | contact half-span (default 5.5, a PA-28); the contact volume is that wide and a third as tall |
| `/sim/mga-wildlife/count/{sparrow,swarm,dragonfly,deer,coyote,frog,tvulture,bvulture,hog,turkey,rabbit}` | how many are near you |
| `/sim/mga-wildlife/slot/sparrow[n]/{back,head,belly,bib,wing}-{r,g,b}` | each small bird's colours (set when it appears) |
| `/sim/mga-wildlife/count/{dolphin,whale}`, `nearest-sea/text` | sea animals near you; the nearest |
| `/sim/mga-wildlife/marine/{surfacings,dived-early,too-close}`, `sea-density` | times sea animals came up, went down early under a low pass, and approach-rule tips; the sea setting (1 = the real numbers, 0 = none) |
| `/sim/mga-wildlife/ground/{fled,flushed}` | ground animals that ran from you; turkeys that flew |
| `/sim/mga-wildlife/holiday/{red-noses,thanksgiving,easter,eggs}` | true on December 24 (red noses on), on Thanksgiving and on Easter Sunday (Denominational); how many eggs are out |
| `/sim/mga-wildlife/holiday/christmas`, `/sim/mga-wildlife/santa-plane/{passes,active,distance-m}` | true on December 24 and 25; Santa's plane passes so far, one flying now, its distance from you |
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
| `Nasal/ground.nas` | deer, coyotes, frogs, wild turkeys, feral hogs and cottontails on the ground; fences; ground strikes; the holidays and the Easter eggs |
| `Nasal/soaring.nas` | turkey and black vultures: thermals, glides, wing rocking and flapping, escape dives, strikes |
| `Nasal/santa.nas`, `tools/santa_models.py` | Santa's plane pulled by Rudolph and the team (December 24 and 25), and its model |
| `tools/vulture_models.py`, `tools/eastman_models.py` | the vulture, wild turkey, feral hog, cottontail and Easter egg models (made in code) |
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
dragonfly (JSBSim); other species (hawks, starlings, swallows, bats and moths need
models first); species-calibrated flight forces.
