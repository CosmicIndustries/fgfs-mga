# mga-seasons

## Holiday moons (Halloween, Christmas, Easter and more)

On a holiday (sim local date) the moon wears a costume: a jack-o'-lantern on October 31, a red
Christmas ornament on December 24 and 25, a disco ball on December 31 and January 1, a heart on
February 14, a shamrock on March 17 and a painted egg on Easter Sunday (worked out for any year,
Gregorian calendar). Any other day the moon is the plain moon.

The costume is a small glowing model 2 km from the eye, kept every frame exactly where FlightGear
draws the moon (worked out the way FlightGear's sky places it), facing you, and a little bigger than the moon so it covers it. It shows only while the moon is above the
horizon and is hidden when a broken or overcast layer lies above you. The sim clock is looked at
every 3 s, so setting the date in Time Settings brings it or takes it away. Seasons > Holiday moon
on / off switches it off (kept between flights).

For a test on any day: `--prop:/sim/mga-seasons/holiday-moon/test-holiday=pumpkin` (or `ornament`,
`disco-ball`, `heart`, `shamrock`, `egg`). The models are made by `tools/make_holiday_moons.py`.

## The red nose (December 24)

On December 24 (sim local date), whatever you fly gets a red lens on the nose, and while the
aircraft's own landing light is on, a soft red-tinted beam ahead of it. Every real light stays as the
aircraft has it. The sim clock is looked at every 3 s, so setting the date in Time Settings brings it
or takes it away. Seasons > Red nose on / off switches it off (kept between flights).

It is placed from the pilot view: 2.25 m ahead of and 0.80 m below the eye, which on the Warrior is
the lower cowl beside its landing light. On other aircraft that is an estimate;
`--prop:/sim/mga-seasons/red-nose/ahead-m=...` and `below-m=...` move it. The beam follows
`/controls/lighting/landing-light` where the aircraft has it (the PA28's switch, through its
electrical system), otherwise `/controls/lighting/landing-lights`.
