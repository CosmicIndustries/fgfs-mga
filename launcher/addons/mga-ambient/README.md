# mga-ambient: real background sound that follows the sim

Rain, wind in the trees, birds, crickets and katydids, cicadas, frogs and distant town traffic, from real field
recordings, played under the aircraft's own sounds. Each one's level comes from the sim, and nothing is
invented: with no rain in the weather there is no rain sound, at 5,000 ft there are no birds, and next to a
running engine you will hardly hear anything else, as in a real cockpit.

Loaded by default by `fgfs-mga` 1.11.0 and later (it is in the launcher's `ADDONS` list).
Menu: **World > Ambient sound settings** (or the **Ambient sound** menu without `mga-menu`).

## What decides each level

`Nasal/model.nas` works out a level in dBA at your ears, once a second, from:

| Input | From |
|---|---|
| Rain | `/environment/rain-norm` (FlightGear's METAR rain: light, moderate, heavy), only below the lowest cloud layer's top and above 0 C (snow is quiet) |
| Wind at the ground | the weather's lowest boundary layer (`/environment/config/boundary/entry[0]/wind-speed-kt`) |
| Temperature at the ground | `/environment/temperature-degc` brought down to the ground at the standard lapse rate |
| Time of day | the sun's height (`/sim/time/sun-angle-rad`) and whether it is before local solar noon |
| Season | the month (`/sim/time/utc/month`) |
| Place | the scenery under and around you (FlightGear's `geodinfo` at the aircraft and 16 points at 300 m and 1 km, every 20 s): forest, open land, built-up land, wetland, water, pavement |
| Height | above ground level; ground sounds fade as an area of sources seen from higher up, plus air absorption |
| View | a closed cabin (cockpit view) cuts outside sounds by about 20 dB and swaps outdoor rain for rain drumming on the cabin |

With live weather on, FlightGear's live METAR drives the rain, wind and temperature. The window says whether the
weather is live or set. The numbers (levels, season tables, attenuations) are engineering estimates from
published ranges, listed at the top of `Nasal/model.nas`; the season tables are for the south-eastern US.

| Layer | When |
|---|---|
| `rain`, `rain-heavy` | rain outside, about 48 dBA in light rain to 62 in heavy, light and heavy recordings cross-faded |
| `rain-cabin` | rain on the cabin in cockpit view: 4 dB under outdoors parked (an estimate), up to 15 dB more as the drops hit a moving aircraft |
| `wind` | wind over 1 m/s: 25 + 2.5 dBA per m/s, more in trees than over open ground |
| `birds-song` | dawn chorus and daytime song, breeding season (Mar-Jul), up to about 58 dBA in woods at dawn |
| `birds-calls` | daytime calls in the rest of the year (cardinals, wrens, jays in a Georgia winter), up to about 47 dBA |
| `insects-night` | crickets and katydids on warm nights (over about 13-20 C), Jun-Oct |
| `cicadas` | hot summer days (over about 22-28 C) in trees, Jun-Sep |
| `frogs` | spring peepers and chorus frogs on mild nights (over about 4-10 C) near wet ground, Nov-Mar in Georgia |
| `traffic` | distant road traffic over built-up land, quieter at night |

The wind level comes from the wind FlightGear has at the aircraft now, so it follows a change of weather. Wind and
the outdoor layers (not rain) are cut below a set frequency per layer before levelling, and stretches where a
recording's microphone was being buffeted are skipped, so you hear the place and not the microphone.

Birds, dogs and voices have their recordings' steady hiss (the recorder's own noise, a far road) turned down
by up to 15 dB, learnt from each recording's quiet moments; the calls themselves are left as recorded. **Listen
to** in the window plays one layer alone, so you can tell which layer a sound comes from. It is a short list with
a scroll bar inside the window (a drop-down there opened upward and ran off the top of the screen).

If anything in the add-on fails, the window's **Status** line says "problem in ..." and the sound fades out, so
a fault shows instead of the switches seeming dead. Paste that line when reporting it.

The **Level** slider shifts everything by -20 to +30 dB and is kept between flights; 0 is the real level next to the engine. **Cabin open** treats the
cockpit view as outside (doors off, open cockpit). The window's lines show what is playing, its level and why.

## How it plays

Each layer has two of FlightGear's sample queues (`play-audio-sample`). Every clip has a sine fade over its
whole length and is 0.25 s shorter than the layer's slot; one queue starts a clip every slot and the other half a
slot later, by the wall clock, so their power always sums to the same level, with no gaps and no clicks. The
queues' volume properties are live, so a change of view or weather is heard at once rather than at the next clip.
Clips are not positioned; they play at the listener.

So a loop never comes round the same way twice, a layer plays its clips (up to six) in a shuffled order, each
once before any repeats and never the same one twice running, and each clip 0.75 dB louder or softer at random
(smoothed by the cross-fade). The cutter also plays each steady layer's clips a touch faster or slower (0 to
1.8 %, about a third of a semitone at most). Birds keep their real pitch.

## Dogs and voices, on the wind

Two layers are single sounds rather than loops: a dog far off and voices on an airfield. Now and then (an
estimated few an hour: dogs over built-up land, fewer over farmland and at night; voices by day where the land
around you is airport pavement or airport ground; fewer in rain; none above about 1,000 ft) one plays at a
random distance (dogs 120-900 m, voices 25-180 m) and direction. Its level comes from the source (a bark about
85 dBA at 5 m, a raised voice 66 dBA at 1 m), spreading, air absorption, the cabin, and the wind the sim has at the aircraft:
downwind up to 3 dB louder, upwind in the shadow zone up to 15 dB quieter (Embleton 1996). The window shows how
often they come and the last one's level, distance and side of the wind. The clips are whole events (a bark
bout, a few words), cut where the event stands out in its band and has died down at both ends, at their real
pitch.

## The recordings

Not in the repository. The Board window's **Update** (step 5b) runs
`tools/build_sounds.py all sources.json ~/.cache/fgfs-mga/ambient-recordings ~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-ambient/Sounds`:

1. For each Freesound id in `sources.json` it reads the sound's own page, keeps it only if the page gives one
   licence and it is **CC0 1.0** or **CC BY 3.0/4.0** (no NC, ND, SA or Sampling+), and downloads its 128 kbps
   preview. It gets one recording per layer first and cuts, so every layer can sound even if the Update is
   stopped; then it downloads the other recordings listed and cuts again, using all of them. Each line prints as
   it happens; a download that stalls gives up after 20 s and is tried again on the next Update.
2. For each layer it cuts up to six clips from the kept recordings, best first. First pass (cheap): A-weighted
   level in 0.25 s steps: steady layers from their steadiest stretches without bangs (6 dB over the stretch's
   median), birds from the busiest stretches in the 1.5-9 kHz band (bangs 10 dB). Second pass, on that ranking:
   a spectrogram (24 bands, 100 Hz-12 kHz, 8 frames a second); a stretch where a short burst stands 12 dB over
   the stretch's own spectrum in three bands (a close voice, dog or car) is passed over. Each animal layer's own
   range (`own_hz`; birds 1.5-12 kHz) is left out of that check, since its calls are short, harmonic and often
   two-voiced by nature. Faint, distant sounds stay. Clips are mono, 32 kHz, high-passed at 30 Hz, A-weighted to
   the same loudness as the real-sounds engine cruise loop (so gain 1.0 means the same for both), with the sine
   fade.
3. It writes `Sounds/clips.xml` (what the add-on loads) and `Sounds/CREDITS.md`: each recording's title, who made
   it, its page, its licence and the parts used. CC BY recordings are credited there as their licence asks.

It runs again only when `sources.json` or the tool changes. A layer whose recordings all fail is simply not
played, and the window says "(no recording)" beside it.

## Tests

- `tests/test_build_sounds.py`: licence gate, cutting, levelling, the sine fade, two queues summing to a steady
  level within 1 dB, download-and-cut end to end with made-up pages and audio (no network).
- `tests/test_nasal.sh`: `Nasal/model.nas` and the player's shuffle and level wobble (`tests/test_player.nas`) in SimGear's own Nasal interpreter (needs `SIMGEAR_PREFIX` and `FG_ROOT`).
- `tests/bench-ambient.sh` (cloud bench only): FlightGear plays the add-on with test-only stand-in clips (each layer
  narrow-band noise at its own frequency) into OpenAL Soft's wave writer; `ambient-probe` steps outside view,
  cockpit view and off and logs every layer's volume; `analyze_capture.py` checks the recording: each layer at
  its logged level, no gaps, outdoor rain swapped for cabin rain in the cockpit, all gone when switched off.
