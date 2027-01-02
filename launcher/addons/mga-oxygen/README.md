# mga-oxygen: the B-17's WWII oxygen system, with the blinkers

FlightGear add-on (fgfs-mga, GPL-2.0-or-later), 1.0.0, 2027-01-01. For FlightGear's B-17 (FGAddon `B-17`,
`fgfs-mga b17`); in any other aircraft it logs "idle" and does nothing.

FGAddon's B-17 has no oxygen system, and FlightGear has no hypoxia model. This adds both, built from the
period manuals. Aircraft systems only: nothing about combat.

## In the sim

- **Oxygen panel** (opens at the start of a B-17 flight; menu **Training > Oxygen**): the pilot's and copilot's
  regulator panels side by side, as the pilot would see them: K-1 pressure gauge (0-500 psi), the A-3
  "blinking eye" flow indicator, AUTO-MIX ON/OFF, EMERGENCY valve (a quarter turn open, or shut), and for the
  pilot MASK on/off, SQUEEZE MASK and his fingernail colour. The rest of the crew shows only as their last
  answer on the interphone. **INSTRUCTOR ON** shows every station's blinker and every system's pressure.
- **Blinkers** open while gas flows through the regulator: on each breath (about 14 a minute), or all the time
  with the EMERGENCY valve open. They stop when the hose is loose, the mask is frozen shut, or the system is
  empty. As the manual warns, a blinking eye only shows that *some* oxygen flows: a badly fitted mask still
  blinks while the man's nails go blue.
- **Crew habits from the manuals**: masks on above 10,000 ft, and from the ground up at night; AUTO-MIX OFF
  over 28,000 ft or when a man's nails go blue; squeezing the ice out of the mask every 3 to 10 minutes. The
  pilot's own mask is yours (the copilot reminds you above 12,000 ft); **MY MASK: CREW** lets the crew do it.
- **Oxygen checks**: the copilot (the bombardier if the copilot can't) calls "Crew, oxygen check" every 5
  minutes above 20,000 ft and every 10 minutes from 10,000 to 20,000 ft. Each station answers nose to tail.
  A hazy man answers slowly and slurred; an unconscious one doesn't answer, is called again, and the copilot
  says who is missing. **SEND SOMEONE** (or, after 45 s, the copilot's own call) sends the nearest free
  crewman back on a walk-around bottle: he fixes the hose, the ice or the mask, cracks the EMERGENCY valve
  to revive the man, shuts it again and walks back.
- **You**: without oxygen above about 18,000 ft your view dims as you get hazy and goes dark when you pass
  out; the copilot notices, puts your mask on, opens your EMERGENCY valve until you come round and shuts it.
  **Settings** (properties, or the panel buttons): `/sim/mga-oxygen/settings/` `pilot-manual` (1),
  `crew-trouble` (1: now and then a moving crewman pulls his hose loose or skips a squeeze), `dim-view` (1),
  `instructor` (0), `check-interval-min` (0 = by altitude), `start-psi` (425).
- **Gas**: four systems of G-1 cylinders (front left 5: pilot, navigator; front right 4: copilot,
  bombardier, engineer; left rear 6: radio operator, left waist, tail; right rear 3: ball turret, right
  waist), filled to 425 psi at 15 C. Use depends on the regulator's mix at cabin altitude and each man's
  work; the gauges also fall as the cylinders cool (gas law), about 60 psi from 15 C to -25 C. Crewmen call
  100 psi and 50 psi ("time to go down").

The interphone lines go to FlightGear's copilot and AI message channels (shown on screen, spoken when
FlightGear's voices are on) and to the log as `mga-oxygen: interphone ...`.

## Sources

Public domain US government works:
- **[SAA]** Army Air Forces, *Survival at Altitude for Heavy and Very Heavy Bomber Crews* (1944), Project
  Gutenberg #66809: A-12 regulator and its mix by altitude (30% at 10,000 ft, 65% at 18,000, 85% at 26,000,
  100% at 30,000), the EMERGENCY valve ("a whole system can be depleted of oxygen in an hour or less if the
  emergency is opened only a quarter of a turn"; "use only to revive an unconscious crew member"), the flow
  indicator ("bouncing ball or blinking eye", types A-1 and A-3), the K-1 gauge (450 to zero; don't go under 50
  psi), 18 G-1 cylinders in four systems and the "5 man-hours per cylinder at 400 psi" duration formula with
  its worked examples, 10 men 7 to 9 hours on a 450 psi charge, time of useful consciousness (26,000 ft 4-6
  min, 28,000 ft 2-4, 30,000 ft 1-2, 38,000 ft 30 s or less), oxygen above 10,000 ft and from the ground up at
  night, checks every 10-15 minutes above 20,000 ft, "over 28,000 feet switch Auto-Mix to OFF", blue nails,
  working the ice out of the mask, walk-around bottles and the recharger hose at every station.
- **[PTM]** AAF *B-17 Pilot Training Manual* (1943), Oxygen: "If you detect freezing, squeeze the mask".
- **[SOP]** 303rd Bombardment Group (H), *Oxygen and Equipment*, 15 October 1944: an oxygen check every five
  minutes while the crew is on oxygen.
- **[AC]** FAA AC 61-107B: time of useful consciousness at 18,000 and 22,000 ft (the 1944 manual has none
  below 26,000 ft).

Estimates (our numbers where the manuals give none) are marked "estimate" in `Nasal/core.nas` and listed in
DECISIONS.md: sea-level AUTO-MIX share, cabin heat, breathing rate, how fast a mask ices, nail colour by
saturation, walking times and the walk-around bottle, how often a hose pulls loose, recovery time.

## Tests

`tests/oxygen-bench-test.sh unit` (34 checks of `Nasal/core.nas` against the manual's numbers, with
SimGear's Nasal), `bench` (the B-17 at 25,000 ft on the cloud bench through fgfs-mga: masks, blinkers, a
check, a frozen mask, a crewman sent back, the pilot passing out and revived), `fly` (the real YASim B-17).
