# Cosmic Wildlife Fleet — birds, insects, ambient ecology, and flyable species

**Status:** architecture and source audit; no wildlife aircraft or AI implementation is claimed complete yet.
**Target simulator:** FlightGear 2024.1.7 on ROCK 5B+.
**Hard requirement:** do not use FlightGear's UFO flight model for wildlife. The UFO FDM is a scenery-inspection controller with throttle-derived translational speed and directly commanded pitch/roll; it is not animal flight physics.

## 1. Two simulation resolutions, one flight model family

Build a Wildlife Flight Dynamics layer with two execution levels:

### Ambient wildlife: reduced-order force-based dynamics

Ambient birds and insects are world agents, not scenery decorations and not UFO aircraft. Each agent owns position, attitude, velocity, angular velocity, mass, inertia, wing geometry, wingbeat state, energy, and a species flight envelope. The simulation integrates forces and moments:

- Lift and induced/profile drag from local relative airflow, wing area, aspect ratio, angle of attack, and species-specific lift curves.
- Wingbeat force and propulsive thrust from stroke frequency, amplitude, phase, and wing kinematics.
- Gravity, wind, gusts, turbulence, and proximity/obstacle forces.
- Tail and asymmetric-wing moments for pitch, roll, and yaw.
- Energy consumption, fatigue, recovery, and glide/soar modes.

Use a reduced-order integration at a bounded AI rate, with force calculations derived from the same species parameter set as the flyable JSBSim aircraft. Do not set latitude/longitude to a target each frame or snap agents to a spline. Position is the integral of velocity; velocity is the integral of acceleration.

Ambient rendering can use batched/instanced meshes and species animation. A custom FlightGear SGSubsystem or an independently testable C++ manager is the preferred long-term implementation. FlightGear's existing model placement manager can attach/update scenery models through property-backed locations, but it is only a renderer/placement facility; it does not supply animal flight mechanics.

### Flyable wildlife: full six-degree-of-freedom JSBSim

Selectable birds and insects are regular FlightGear aircraft with a JSBSim FDM:
- Rigid-body translation and rotation; mass, CG, inertia tensor, aerodynamic reference geometry and moments.
- Species-specific lift/drag/stall curves, stability derivatives and damping.
- Wingbeat-driven aerodynamic forces, propulsion and moments, plus visual wing kinematics.
- Wind/gust/turbulence response and energy limits.
- Controls mapped to species biomechanics, not airplane control-surface assumptions.
- Normal FlightGear aircraft set file, model, sound, views and controls. The package selects JSBSim, never `ufo`, `null`, or a teleport controller.

The existing Cosmic `aircraft/next-gen/tools/fdmgen.py` is the project precedent for generated JSBSim configs. It already emits normal rigid-body FDM sections and uses JSBSim `external_reactions` plus FCS functions for aircraft-specific forces (e.g. catapult, holdback and arrestor-hook loads). A wingbeat propulsion model can be developed with that same mechanism, but force-law syntax and numerical stability must be verified against the pinned JSBSim build before it is accepted.

## 2. Flight-mechanics model

### Shared state and coordinate conventions

Each species definition supplies:
- mass range and mass distribution;
- wing area, span, mean aerodynamic chord, wing loading and aspect ratio;
- wingbeat frequency range, stroke amplitude, wingbeat phase and phase offsets;
- tail geometry and control authority;
- lift/drag/stall and damping data;
- maximum muscle/flight power, endurance, recovery and glide performance;
- takeoff/landing constraints and collision envelope.

All parameters need a provenance field: measured, published estimate, fitted, or provisional. No invented numbers are labelled measured.

The force model uses air-relative velocity, not ground speed. Wind is subtracted before evaluating dynamic pressure. A first-order model is:

`q = 0.5 * rho * |V_air|^2`

`L = q * S * CL(alpha, wingbeat, configuration)`

`D = q * S * CD(alpha, wingbeat, configuration)`

`T = wingbeat_thrust(frequency, stroke_amplitude, phase, airspeed)`

Moments include aerodynamic stability/damping and left/right or fore/aft wingbeat differences. For low-speed flapping flight, `CL` and `T` must include unsteady wing kinematics; a conventional fixed-wing polar alone cannot model hovering. Avoid double-counting lift between the conventional aerodynamic surfaces and explicit flapping forces.

### Bird mechanics

- Flap: positive mechanical power, wingbeat produces lift and thrust.
- Flap-glide: alternate powered strokes and unpowered glides to manage energy.
- Glide: wings extended; lift/drag and sink rate come from the aero model.
- Soar: use ambient vertical velocity and wind shear; thermalling birds bank and circle based on available updrafts.
- Perch/launch/landing: distinct ground-contact, leg impulse and transition states.
- Gust response: species-specific inertia, wing loading and control authority determine the response; do not give sparrows and vultures the same gust model.

Flyable bird controls: throttle axis requests wingbeat frequency/power; pitch controls tail/wing incidence; roll requests left/right differential wingbeat or asymmetric lift; yaw uses tail/wing asymmetry. Include a real glide/soar mode. A bird cannot maintain powered flight indefinitely at a fixed throttle if the species energy budget is depleted.

### Insect mechanics

Insects require a separate parameter family, not bird coefficients scaled down:
- Dragonflies: four independently phased wings; phase and amplitude differences produce translation, hover, braking and yaw.
- Bees/bumblebees: high-frequency flapping, hover/approach control, gust sensitivity, payload/nectar mass changes, and energy/temperature state.
- Butterflies: lower-frequency flapping, glide phases, and wind-assisted travel.
- Small insects: low mass and low inertia make gusts, boundary-layer effects and numerical integration especially important.

For the first flyable insect, choose a dragonfly because its four-wing actuation makes the six-axis control problem explicit and visibly different from a bird. Use conservative integration substeps and test the force model at hover, transition, forward flight, braking, and gust entry.

## 3. Ambient ecology and agent behavior

Ambient behavior is separate from the flight integrator. It chooses goals and control requests; the force model decides how the animal can physically achieve them.

### Flocking and swarming

Use neighborhood-limited interactions, not all-to-all comparisons:
- separation prevents collisions;
- alignment encourages similar velocity/heading;
- cohesion keeps a flock together;
- obstacle and terrain avoidance constrain routes;
- wind-aware route selection changes effort and formation.
Add species-specific formation rules: geese/V formations, shorebird murmurations, starling-like dense flocks, swallow feeding groups, and loose soaring aggregations. These are behavior profiles, not one universal Boids preset.

### Game-theoretic behavior

Model local decisions as repeated games with bounded payoffs. Agents should respond to resource value, risk, group size, energy and memory; do not script fixed outcomes.

**Anti-predator vigilance — volunteer's dilemma.** A sentinel pays a vigilance cost `c`; the group receives benefit `b` if at least one individual watches. For a group of `n` and `b > c`, a symmetric mixed-strategy reference probability is:

`p_watch = 1 - (c / b)^(1 / (n - 1))`

Use this as a baseline, then adjust for position, hunger, visibility, prior alerts and individual condition. Alarm propagation has a latency and false-positive cost.

**Food/perch contests — Hawk-Dove game.** Let resource value be `V` and contest injury/energy cost be `C`. When `C > V`, the symmetric hawk frequency is `V / C` in the classic two-strategy model. Use it as a starting payoff model for territorial birds or insects contesting a scarce feeding site, not as a claim that every species behaves identically.

**Producer-scrounger foraging.** Compare the payoff from searching/discovering a patch against joining another agent's discovered patch. Search efficiency, patch size, handling time, depletion, group size and predation risk determine whether an animal searches independently or follows/scrounges.

**Predator-prey pursuit/evasion.** A hawk, falcon, dragonfly or other hunter selects pursuit trajectories that trade interception probability against energy and collision risk. Prey selects escape maneuvers that trade distance gained against turning cost, wing loading and nearby obstacles. Use bounded acceleration/turn rates from the flight model; no instant direction reversals.

**Territory and mating competition.** Resource value, season, territory quality, dominance/injury costs and opportunity cost can drive contest, retreat, display or avoidance. Keep reproductive behavior as a later optional subsystem with explicit welfare/content safeguards; do not make ambient populations endlessly reproduce.

### Insect-specific collective behavior

- Honeybee-like colony agents: scouts search; discovered resource quality is communicated; recruits choose whether to follow information or search independently. Recruitment is probability-weighted by quality, distance, handling time and colony demand.
- Bumblebees: individual foraging with local resource depletion and flower-choice learning, not honeybee colony-level recruitment by default.
- Butterflies: patch choice and wind-assisted migration with rest/nectar stops.
- Dragonflies: territory/perch patrol and aerial prey interception.

## 4. Population, habitat, weather and performance

- Habitat layers: coastal marsh, estuary, beach/dune, freshwater wetland, pine/hardwood forest, farm/open field, urban/suburban, and airport/airfield fringe.
- Time-of-day and season affect activity windows, feeding, migration, breeding and roosting.
- Weather affects flight behavior: wind direction/speed, gusts, thermals, rain, cloud/visibility and temperature. Tiny insects should be affected much more strongly than large birds.
- Population counts are bounded by habitat suitability and performance budget. Add deterministic random seeds so test scenarios reproduce.
- Use distance/importance LOD: full agent dynamics close to the user; reduced flock-centroid/formation state at medium range; batched impostors or sparse events at far range. Do not run hundreds of full JSBSim instances on the ROCK board.
- Use a spatial hash/neighbor grid for flock and collision interactions. Cap active agents per habitat and update behavior less often than the FDM/render loop.
- Ambient wildlife can be disabled independently of flyable wildlife; per-species and global density/behavior sliders are required.

## 5. Initial species roster

The first roster should prioritize clearly different mechanics and behaviors over sheer count.

| Group | Species archetype | Distinctive flight/behavior |
|---|---|---|
| Bird | House sparrow | Small flapping bird; short bursts, perch/launch, quick low-altitude turns |
| Bird | Barn swallow | Fast agile flapping, aerial insect feeding, tight group maneuvers |
| Bird | Turkey vulture | Broad-wing glide and thermal soaring; low-energy circling |
| Bird | Osprey | Soaring and powered search; fish-hunt dive as a later scenario |
| Bird | Great blue heron | Slow wingbeat, long-legged takeoff/landing, wetland routes |
| Bird | Canada goose | Heavy wing loading, flock coordination, formation flight |
| Insect | Dragonfly | Four-wing hover, acceleration, braking and aerial pursuit |
| Insect | Monarch butterfly | Flap-glide flight, wind-assisted migration, nectar stops |
| Insect | Honeybee | Hover/approach, payload changes, colony recruitment |
| Insect | Bumblebee | Hovering with larger payload and individual flower choice |
| Insect | Firefly | Low-speed night flight and light signaling; later visual/behavioral profile |

Start with one bird and one insect flyable prototype: **house sparrow** and **dragonfly**. Ambient populations can use additional species profiles with simpler LOD models. Each species requires a documented source packet for weight, wingspan, wing area, flight-speed range, wingbeat range, glide ratio or hover envelope, and relevant habitat/behavior. Do not fabricate species parameters to fill missing fields.

## 6. Test gates

### FDM and biomechanics
- XML parses and JSBSim loads the FDM without unknown functions/properties.
- Mass, CG and inertia are positive and physically consistent.
- Bird: stable trim, powered climb, flap-glide transition, glide descent, stall/recovery, turn/bank, landing/perch, gust response and power depletion.
- Dragonfly: stable hover, forward transition, lateral translation, braking, yaw/roll coupling, gust rejection, power limit and safe recovery.
- Validate lift, drag, required power, turn rate and endurance against measured/published references. Distinguish fitted parameters from independently validated outcomes.
- Wing animation phase matches the aerodynamic wingbeat state; no cosmetic flapping disconnected from the forces.

### Ambient agents and game theory
- Deterministic seeded behavior tests.
- Neighbor lookup scales sub-quadratically for test populations.
- No agent teleports or exceeds its species envelope.
- Flock cohesion/separation and collision avoidance remain stable around terrain, trees, buildings and the user aircraft.
- Vigilance/foraging game frequencies respond sensibly to group size, reward, cost and risk.
- Predator escape respects turn/acceleration limits and does not tunnel through terrain.
- Population, particle/model count and CPU time remain bounded on ROCK 5B+.

## 8. Implemented research code (not yet connected to FlightGear)

The branch now contains a pure-Python game-theory kernel at `aircraft/wildlife/ecology.py` with unit tests at `aircraft/wildlife/test_ecology.py`. It implements:
- symmetric volunteer's-dilemma vigilance probability;
- Hawk-Dove equilibrium frequency and payoff matrix;
- expected foraging utility including patch share, detection, handling, flight energy and predation risk;
- stable softmax action probabilities and caller-seeded action selection;
- pursuit/evasion expected utility including capture reward, energy, injury and collision penalties.

These functions are designed as small, deterministic behavior primitives to call from a future wildlife manager. They do **not** create agents, move models, implement flock flight, or control the flyable JSBSim aircraft yet. CI runs the unit tests; successful unit tests validate the formulas and implementation, not ecological calibration or in-simulator behavior.

## 7. FlightGear source findings and implementation decision

- FlightGear's `FGAIStatic` is explicitly a static object. It is suitable for perched/resting models, not flying wildlife.
- `FGAIAircraft` has waypoint/target-speed/heading/altitude AI movement. It is useful for traffic-like ambient routes but is still an AI kinematic path controller, not a bird/insect biomechanical FDM.
- FlightGear's `FGModelMgr` places and updates scenery models through `/models/model[]` property nodes. It is a rendering/placement service, not an FDM.
- FlightGear's UFO model is controlled by a special FDM that derives speed from throttle and directly advances attitude/position. It is explicitly unsuitable and will not be reused.
- The appropriate scalable route is a new wildlife agent subsystem (or isolated testable wildlife dynamics library) for ambient force-based agents, plus individual JSBSim aircraft packages for flyable species.

Source references:
- [FlightGear AI manager](https://github.com/FlightGear/flightgear/blob/next/src/AIModel/AIManager.cxx)
- [FlightGear AI aircraft controller](https://github.com/FlightGear/flightgear/blob/next/src/AIModel/AIAircraft.cxx)
- [FlightGear static AI object](https://github.com/FlightGear/flightgear/blob/next/src/AIModel/AIStatic.cxx)
- [FlightGear dynamic model placement manager](https://github.com/FlightGear/flightgear/blob/next/src/Model/modelmgr.cxx)
- [FlightGear UFO flight model](https://github.com/FlightGear/flightgear/blob/next/src/FDM/UFO.cxx)
- [Cosmic JSBSim generator precedent](https://github.com/CosmicIndustries/fgfs-mga/blob/audit/fix-carrier-demo-ci/aircraft/next-gen/tools/fdmgen.py)

