# mga-seasons

## Holiday moons

On a holiday (sim local date) the moon wears a costume. Seasons > Holiday moon has two settings,
kept between flights, and an off switch:

- **Non-denominational** (the default): a jack-o'-lantern on Halloween (October 31), a disco ball on
  December 31 and January 1, a heart on Valentine's Day (February 14), a shamrock on St Patrick's Day
  (March 17), and the seasons' turning points: a blossom at the spring equinox, a sunflower at the
  summer solstice, a maple leaf at the autumn equinox and a snowflake at the winter solstice (south
  of the equator the seasons swap). An equinox or solstice falls on the local date of its instant.
- **Denominational**: all of the above, plus holy days of several faiths, each on its own calendar:

| Day | Costume | Date from |
|---|---|---|
| Christmas Eve and Day (December 24-25) | red and gold ornament | fixed |
| Christmas on the Julian calendar (January 6-7) | ornament | fixed |
| Easter Sunday | painted egg | Gregorian computus |
| Pascha (Orthodox Easter) | red egg (the Orthodox custom) | Julian computus |
| Hanukkah, eight days | hanukkiah with that night's candles, lit from the right; the first on the evening before the first day, one more each nightfall | Hebrew calendar |
| Eid al-Fitr (three days), Eid al-Adha (four days) | fanous lantern | Umm al-Qura calendar |
| Diwali | diya (oil lamp) | Hindu lunisolar calendar, India's date |
| Lunar New Year | red lantern | Chinese calendar |
| Vesak | lotus | Buddhist lunisolar calendar, Singapore's date |
| Yule (the winter solstice) | evergreen wreath round a golden sun, in place of the snowflake | astronomical solstice |

The moving dates are in `data/holiday-dates.xml` (2025 to 2045; Diwali to 2035, as far as the
published table goes), written by `tools/make_holiday_dates.py` from python-holidays (its Hebrew,
Umm al-Qura, Hindu, Chinese and Buddhist calendar tables) and PyEphem; each row says which calendar
it comes from. Where communities keep a day differently, the costume follows that one calendar:
moon-sighting communities may keep Eid a day later than Umm al-Qura, and Diwali and Vesak dates
differ by country. Outside the table's years those days are skipped. When two days fall together
the costumes take turns, a minute each.

The costume is a small glowing model 2 km from the eye, kept every frame exactly where FlightGear
draws the moon (worked out the way FlightGear's sky places it), facing you, a little bigger than the
moon so it covers it. It shows only while the moon is above the horizon and is hidden when a broken
or overcast layer lies above you. The sim clock is looked at every 3 s, so setting the date in Time
Settings brings it or takes it away.

For a test on any day: `--prop:/sim/mga-seasons/holiday-moon/test-holiday=pumpkin` (any costume
name, such as `hanukkiah-3` or `lotus`); `/sim/mga-seasons/holiday-moon/today` lists the costumes
for the current date. The models are made by `tools/make_holiday_moons.py`.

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
