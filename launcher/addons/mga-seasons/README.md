# mga-seasons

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
