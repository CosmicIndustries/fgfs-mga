# mga-career: career mode and missions

Career mode for the fgfs-mga sim. Turn it on and every graded lesson pays by its score, the
airplane you fly is billed by the Hobbs meter, and what you save buys a T-hangar and a house that
then stand at your home field. Missions pay too; the first is the **Bigfoot photo hunt**. The
**fish passage survey** at Juliette Dam is a calm one with no pay.

The money is game money and the rates are game numbers (`data/career-rates.xml`). The flying is
the same sim: nothing here changes an aircraft or the world.

`install.sh` puts it in `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-career/` and `fgfs-mga` loads it
by default (it's in the `ADDONS` list). If your `~/.config/fgfs-mga/config` sets its own `ADDONS`,
add `mga-career` there.

## Playing

- **Career** menu, *Start career*, or launch with `fgfs-mga --career`. It stays on (it's saved)
  until *Pause career*. You start with $500.
- **Ctrl-Q** shows the career window: balance, this flight's Hobbs and rental so far, how far you
  are toward the hangar and the house, the hunt, and the last transactions.
- **Lessons pay** (the `mga-lessons` add-on, Lessons menu or `--lesson`): base pay x score/100,
  plus 25% when it meets the standard. A *not yet* pays half of that; an incomplete lesson
  (go-around, stop, time-out) pays nothing. Bases: Warrior pattern $200, straight-and-level $150,
  cross-country to Macon $600, Macon ILS $450, R22 autorotation $350.
- **Rental** runs while engine 1 runs and is billed when it stops (or when you close the sim).
  Like a real Hobbs meter it shows tenths of an hour, and you pay for the tenths it moved: a
  9-minute flight on a meter at 0.05 bills 0.1 now and the rest carries over. Wet rates per hour:
  Warrior $175, Archer $185, 172 $175, 182 $225, Seneca $425, Skymaster $350, R22 $325, Cub $140,
  Zlin $260, Citabria $160, anything else $200.
- **Saving for**: the T-hangar ($30,000) and the house ($160,000). When you have the money,
  *Career > Buy the hangar* (or house). It appears at your home field (KEZM unless you change it),
  beside the longest runway. *Move the hangar in front of me* puts it 36 m ahead of where you're
  parked, facing you, if the first spot lands on something; *Make this airport my home field*
  moves both.

## The Bigfoot photo hunt

*Career > Bigfoot photo hunt* (or `fgfs-mga --bigfoot`). He's been seen causing a ruckus 4 to 12 nm
from you; the report gives a spot and says he's within 2 nm of it. *Where's the sighting?* gives
the bearing and distance from where you are, and the time left (60 minutes).

- When you're within 1.5 nm of him and below 2,000 ft above the ground, the farmer who called it in
  talks you on by radio every 30 seconds: his clock position from your nose and how far.
- He's 2.7 m (about 9 ft) tall and walks at a person's pace, turning now and then and steering
  clear of water. Fly at him below 300 ft and within 250 m and he runs.
- **Ctrl-O takes a photo**, from the cockpit view only (V changes views). Zoom the view like a
  camera's zoom: **x** zooms in, **X** out, Ctrl-X resets. Look around with the view keys or the
  mouse; the photo is what you're looking at.
- A photo is **clear** when he fills 4% of the picture's height or more ($1,500, or $1,800 when he's
  in the middle of the picture), **blurry** from 1.5% ($250), and a **speck** below that. The
  ground between you and him spoils it. With the normal 55-degree view a clear photo needs you
  within about 300 to 400 ft of him (it depends on your screen's shape); zoomed to 12 degrees,
  about 1,400 to 1,900 ft.
- A clear photo ends the hunt and pays. Otherwise the hunt pays your best photo when you call it
  off or time runs out. Every photo also saves a real screenshot (FlightGear's own, in your
  screenshot folder), and every hunt goes into `missions.jsonl` with each photo's grade, distance
  and zoom.
- The Skymaster is the best camera ship: slow, high wing, and you can see down past the engine
  out front.

For a quick look without flying (the board check), add
`-- --prop:/sim/mga-career/bigfoot/close=true` to `fgfs-mga --bigfoot`: on a runway he stands in the
grass 5 m (16 ft) past the left edge, about 16 deg left of the nose (clear of the Warrior's windshield
post and compass), and a photo zoomed in a little with x is clear. Off a runway he stands on open
ground close-m ahead, close-deg right. `close-side-deg` changes the runway angle.

## Missions in order

With the career on, each mission opens when the one before it is done (`Nasal/progress.nas`):

1. a paid lesson (any graded mga-lessons lesson);
2. the Bigfoot photo hunt (a clear photo);
3. the fish passage survey at Juliette Dam (all five spots);
4. a sterile fly release job billed in full;
5. an ag spraying job billed in full. Ag work runs March to November (`data/ag-jobs.xml`), so in winter this
   step waits for the season, as it does for real ag operators.

Starting a mission out of turn gives a tip with the next one instead. Taxes, rental, the hangar and the house run
alongside and are not steps. Progress is kept in `career.xml` under `progress/`; the first time, an existing
career's ledger and mission lines fill it in, so nothing already done has to be done again. With the career off,
in the test career (`--career-test`) or with `--prop:/sim/mga-career/all-open=true`, every mission is open.

`fgfs-mga career` is the career launcher: a window with your balance, Hobbs hours and what you own, the missions
in order (Done, Next, Locked), each mission's airport, aircraft and briefing, and a Fly button that starts
FlightGear with that mission (`fgfs-mga career list`, `fgfs-mga career fly ID` without a screen). It is also on
the menu entry's right-click list. `--prop:/sim/mga-career/fishway/autostart=true` starts the survey at launch.

## The fish passage survey (Juliette Dam)

*Career > Fish passage survey (Juliette Dam)*. A calm one: no timer, no score and no pay. Fly the
Ocmulgee River at Juliette, Georgia (the dam is about 18 nm north-northwest of Macon, 33.106 N 83.795 W) low
and slow, and photograph five spots from the cockpit with Ctrl-O for a nature-like fish bypass on
the east bank:

1. the pool below the dam, where fish gather;
2. the bypass entrance on the east bank;
3. the bend through the floodplain;
4. the bypass exit above the dam;
5. the dam face (1921), which the bypass leaves standing.

A photo counts when the spot is in the picture, within 0.6 nm, not behind the ground, and you are
below 2,000 ft above the ground. Each spot counts once; with several in the picture, the one nearest
the middle counts. *Where's the next survey spot?* gives the nearest one left. When all five are in,
the bypass is drawn on the ground: a winding channel with four wider, deeper resting pools and a
trail beside it, draped on FlightGear's terrain. It stays drawn whenever you fly within 15 km of the
dam on later flights. The photos go to `photos.jsonl` and the logbook like any mission photo, and
the mission to `missions.jsonl` (paid 0).

Where the numbers come from (`tools/make_fishway.py` writes `data/fishway.xml`; run it with
`--osm FILE` to check the route against OpenStreetMap's water):
- the dam: National Inventory of Dams, Juliette Power Dam (GA04979) and East Juliette Project Dam
  (GA03019), 20 ft high, built 1921; the dam line from OpenStreetMap;
- the river, its islands and the pond east of it: USGS's National Hydrography Dataset and
  OpenStreetMap (the route stays on land, more than 12 m from the water, except where it meets it);
- the slope: about 800 m of channel for the dam's 20 ft is 1:131. The Federal Interagency
  Nature-like Fishway Passage Design Guidelines (NOAA, 2016) and USFWS's Fish Passage Engineering
  Design Criteria (2019) give 1:30 as the steepest slope for American shad.

The route is laid out for the sim, not an engineering design: no survey of the ground, the flows or
the land's owners went into it.

## The Bigfoot model

`Models/bigfoot.ac` (with `bigfoot.png`) is the realistic one: a Gigantopithecus-style giant ape
walking upright, 2.74 m (9 ft), 18,000 triangles, one 2048 texture, long hanging locks of hair, a
friendly face. `tools/make_bigfoot_blender.py` builds it in Blender (the `bpy` module, Blender 5.x,
headless) and `tools/glb_to_ac.py` turns its GLB into AC3D:

    python3 tools/make_bigfoot_blender.py /tmp/bigfoot --preview
    python3 tools/glb_to_ac.py /tmp/bigfoot/bigfoot.glb Models/bigfoot.ac --tex 2048

The head and jaw follow `data/gigantopithecus-jaw.json` (lower teeth from Zhang and Harrison 2017;
jaw ratios from Frayer 1973, using Woo 1962's measurements; values worked out from them are marked
derived). `model` in the add-on's settings picks another: `box` (the old box figure,
`bigfoot-box.ac`, from `tools/make_models.py`) or `creepy` (`bigfoot-creepy.ac`, the first Blender
pass, kept for a night hunt).

With `realistic` (the default), the creepy one comes back only on Halloween night (sim local date
Oct 31, and Nov 1 until 6 AM): every hunt that starts in the 3 AM hour, and about one night hunt in
ten (sun 5 deg or more below the horizon). Daytime hunts are always the friendly one. To see him,
start with `--start-date-lat=2026:10:31:03:00:00`, or change the date and time in Time Settings during a hunt: the clock is looked at every few seconds and he swaps. `creepy-halloween-only` (true), `creepy-at-3am`
(true) and `creepy-night-chance` (0.1) set this; `creepy-halloween-only=0` lets him in on any night,
and `creepy-at-3am=0` with `creepy-night-chance=0` turns him off.
About one career start in twelve, the tip after "Career on" is a joke patch note: "Patch notes:
removed creepy Bigfoot." It is an Easter egg in the sim, not a real change note.

## Photos and the logbook

Every Ctrl-O photo is kept: a line in `photos.jsonl` (real local time, sim time, what was in it, how
clear, how far, where, aircraft, pilot) and the screenshot copied into `photos/`. `fgfs-mga logbook`
lists them under the Logbook flight they were taken on; photos taken on the ground (the Logbook keeps
only flights that leave the ground) are listed apart. If FlightGear could not save the screenshot,
the line is kept with no picture.

Once you own the house, your newest photos (up to 6, with pictures) hang framed inside it on the
back wall, facing the open front door. The house now has a room: floor, ceiling, walls and a
doorway. The gallery is written next to the pictures (`photos/gallery-N.ac`) and placed with the
house, and it is rebuilt after each new photo.

## Ag jobs, crop prices and farm programs

Spray and seeding work in an ag aircraft with a hopper (AT-502B 500 gal, AT-802 800 gal, Ag-Cat
300 gal, Dromader 660 gal, An-2 370 gal). Rules and their sources are in `data/ag-jobs.xml`.
- **Seasons** follow south Georgia row crops: wheat fungicide Mar-Apr, peanut leaf spot fungicide
  Jun-Sep, corn fungicide at tassel Jun-Jul, soybean sprays Aug-Sep, cotton defoliation Sep-Oct,
  cereal rye cover crop seeded into standing cotton Sep-Nov. December to February has none.
- **Pay** is the 2026 Iowa Farm Custom Rate Survey (Iowa State University): aerial spraying $12.00
  an acre, aerial cover crop seeding $14.70 (the farmer buys the product; Georgia publishes no
  survey). A finished field (95% covered) bills every acre; Call off bills what you covered.
- **Demand** follows the real world price of each crop (the IMF series on FRED, fetched at most
  once a day into `Export/mga-career/crop-prices.csv`; a saved copy is used when FRED can't be
  reached, and the job board says which): weekly offers = a base number x the newest price over its
  5-year average, 0.5 to 1.5. That link is an estimate.
- **Farm programs** pay the farmer, not the pilot. EQIP's cover crop practice (340) pays part of
  the farmer's cost, which is why the fall seeding work is there; crop insurance and ARC/PLC keep
  fields planted when prices fall. Your tax break is the Form 4136 credit on fuel burned for farm
  work (here every job's fuel, as when the farmer waives the credit to the applicator), which the
  In-game Revenue Service takes off your federal tax.
- **Flying it:** Career > Take an ag job puts the field (orange edge) on open land 2-6 nm away and
  says where, which way the rows run and how big it is. Spray at 20 ft AGL or lower (seed 40 ft)
  with the boom on (`/controls/ag/spray`; auto-boom, on by default, opens it over the field at
  height like an ag GPS flow controller). The swath is the lightbar's width. The hopper empties at
  the job's gallons per acre: stop on the ground and Reload the hopper. Ag job status says how much
  is covered, what's left in the hopper and where the field is.

## Bug drop jobs (sterile insect releases)

Real release programs, flown their way (sources and figures in `data/release-jobs.xml`):
- **Sterile Medfly, Los Angeles Basin** (base Los Alamitos, KSLI): lines 1/4 mile apart at 2,000 ft
  AGL (1,000-3,000), about 140 kt, 31,250 flies a square mile each release, a chilled box of about
  6.4 million flies.
- **Sterile Medfly, Tampa Bay and Miami port areas** (base Sarasota-Bradenton, KSRQ): lines 1/6 mile
  apart at 1,400-1,700 ft AGL, boxes of about 7 million.
- **Sterile New World screwworm, south Texas border** (base McAllen, KMFE, near the Moore Air Base
  dispersal facility): about 2.5 million flies a flight; its line spacing and altitude aren't
  published in the sources here, so the Los Angeles values stand in (an estimate).

Each week each program offers one block of 4 to 64 square miles over its real area. Take it within
60 nm (the job board says where to fly first). Fly evenly spaced lines inside the block at release
altitude; the release machine (`/controls/ag/release`, auto-release on by default) meters the
program's density out of the box, and nothing goes out when the air is below 0 C (the program
doesn't release then). Load another box on the ground when it runs out. Pay is an estimate ($40 a
square mile a release; no pay figure is published), billed in full at 95% of the block. These flights
aren't farm work, so they get no farm fuel credit. Beneficial insects: US releases are by drone or on
the ground now, and no fixed-wing program was found, so none is offered.

## The In-game Revenue Service (taxes)

A game, not tax advice, and not the real IRS. Your career is run as a self-employed pilot's
business, with the real 2026 rules (figures and sources in `data/tax-rules.xml`):
- Lesson and mission pay is income; aircraft rental is a cost; a hangar you buy is depreciated
  over 39 years, straight line from mid-month (the house is personal, so it isn't).
- From the profit: self-employment tax (15.3% of 92.35%, Social Security only up to the $184,500
  wage base, none under $400), federal income tax (the $16,100 standard deduction, the 20%
  qualified business income deduction, the 2026 brackets) and Georgia's 4.99% flat tax after its
  $15,000 standard deduction.
- Estimated tax is due Apr 15, Jun 15, Sep 15 and Jan 15 once you'd owe $1,000 or more: 25% of
  90% of this year's tax, or of 100% of last year's once you've filed a year, or less when the
  money came in late in the year (the annualized method, Schedule AI). A late or short payment
  costs interest at the IRS underpayment rate (7% for 2026) until it's paid.
- After the year ends, File last year's tax return: what's left is billed (or refunded), with any
  underpayment penalty, and Georgia's tax.
- Fuel burned on ag jobs gets the Form 4136 farm credit (19.3 cents a gallon for avgas, 24.3
  for jet fuel).

Career menu: In-game Revenue Service: where I stand; Pay estimated tax; File last year's tax
return. A reminder shows when you start the career and an estimate is due within 14 days, is late,
or last year's return is ready. Dates are your computer's (as the ledger's); a test can set
`/sim/mga-career/test-date` to `YYYY-MM-DD`. Not modelled: wages, other income, itemized
deductions, the QBI wage limits, state estimated tax and its penalty, and the first-year rule that
no prior-year tax means no penalty (here the first year uses the 90% rule).

## A test career

`fgfs-mga --career-test` (or `--prop:/sim/mga-career/profile=NAME`) runs a separate career in
`Export/mga-career-test` (or `mga-career-NAME`): its own balance, ledger, photos and buildings.
Board checks use it, so trying things never touches your own career.

## Files

In `~/.fgfs/Export/mga-career/`:
- `career.xml`: your career (on/off, balance, Hobbs total, home field, what you own and where).
- `ledger.jsonl`: one line per transaction (schema `mga-career-ledger/1`): `utc`, `kind`
  (`start`, `lesson`, `mission`, `job`, `rental`, `purchase`, `tax-estimate`, `tax-federal`,
  `tax-penalty`, `tax-state`), `amount_cents`, `balance_cents`, `memo`,
  and for rentals `hobbs_tenths` and `rate_per_hour`.
- `missions.jsonl`: one line per finished mission (schema `mga-career-mission/1`).
- `fishway-bypass.ac`: the drawn fish bypass, written when it's drawn.
- `career-rates.xml` (optional): copy `data/career-rates.xml` here and change any number; the
  add-on reads your copy first.

`tools/career_report.py` prints your statement (`--json` for programs, `--check` to check the
ledger adds up).

## Settings

Properties under `/sim/mga-career` (defaults in `addon-config.xml`): `autostart` (turn the career
on at start), `popups`, `screenshots` (a mission photo also saves a screenshot),
`bigfoot/autostart`.

## Tests

`../tests/career-bench-test.sh unit` checks the Nasal syntax, runs the money and photo-geometry
unit tests in SimGear's own interpreter (`career-core-test.nas`: pay, the Hobbs tenths, rate
lookup, where a target lands in the picture with heading, view offsets, pitch and bank, and the
photo grades), checks the XML and the ledger tool, and checks the models match
`tools/make_models.py`.

`../tests/career-bench-test.sh unit` also runs the mission order unit tests (`progress-test.nas`), and
`../tests/career-order-bench-test.sh` flies the bench in a separate career whose files already hold a paid lesson
and a finished survey: progress fills from them, the survey and the release wait for Bigfoot, a clear Bigfoot photo
opens them. `../../tools/tests/test-career.sh` tests the career launcher.

`../tests/fishway-bench-test.sh` checks `data/fishway.xml` against its generator and flies the
Warrior in the air over PHNL on the cloud bench with the test-only `fishway-driver` add-on (the
bench has no Georgia scenery, so the survey site is moved ahead of the aircraft): photos looking
backwards and above the height limit count nothing, each of the five spots counts once, then the
mission line, the photo lines, the career state and the bypass model (drawn, taken away 60 km off,
drawn again) are checked, and a picture of the drawn bypass is saved.

`../tests/career-bench-test.sh flight` flies one real Warrior pattern on the cloud test bench
(`tests/bench/`) with the pattern lesson, career mode on and the test-only `career-driver`
add-on, which runs a Bigfoot hunt (a photo from the ramp; on downwind, photos looking ahead,
looking down zoomed to 30 degrees and to 12 degrees, expecting not in frame, blurry and clear) and
buys the hangar from a test rates file. Then it checks the ledger: the start, the mission pay, the
purchase, the lesson pay and the rental by the Hobbs, adding up.

The models (Bigfoot, the hangar, the house) are original, made from boxes by
`tools/make_models.py`.
