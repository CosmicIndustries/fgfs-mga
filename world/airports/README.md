# fgfs-mga airport data

FlightGear 2024.1.7's own data for KEZM (Heart of Georgia Regional, Eastman) is from 2013: runway 02/20,
CTAF 123.00, no tower or ground frequency and no taxi network, so every flight started on the runway and
COM1 was tuned to the wrong frequency. This folder fixes that with newer community data.

| File | What it is |
| --- | --- |
| `source/KEZM.apt.dat` | KEZM's entry from FlightGear fgdata `next`, `Airports/apt.dat.ws3.gz` (the X-Plane Scenery Gateway export, GPL-2.0-or-later; sha256 of the .gz 82df60d7...cce, read 2026-12-17) |
| `aptdat_to_fg.py` | turns an apt.dat entry into FlightGear's ground network, tower view and an apt.dat override (standard library only) |
| `scenery/` | its output, installed by `install.sh` to `~/.fgfs/fgfs-mga-scenery`, which `fgfs-mga` puts first in `--fg-scenery` |
| `pavement_overlay.py`, `earcut.py` | draws the taxiways, ramps, painted lines and signs of `source/KEZM.apt.dat` on FlightGear's own ground (below) |
| `test_pavement_overlay.py` | its checks: tile number, counts, faces up, lies on the ground, signs, FlightGear's textures, taxiway A where the FAA diagram has it, grass only off the new pavement, nothing made with no tile |
| `test_airports.py` | checks: regenerates byte for byte, every arc valid, every ramp spot taxis to both runway ends and back, a hold point before every runway entry, nothing crosses the runway, real tower/ground frequencies |

What the KEZM data gives you:

- Taxiways A to H with hold-short points where C to H meet runway 02/20 (AI traffic and ATC add-ons use them).
  Checked against FAA airport diagram AL-5469, cycle 2613 (24 Dec 2026 to 21 Jan 2027): A and B within about
  2 m; the Gateway's "I" (apron connector from B to the tower ramp) is unnamed there, so it is unnamed here too
  (`TAXIWAY_NAMES` in the converter).
- Nine ramp spots: GA1, GA2, GA3 and "New Ramp Start 94" to "New Ramp Start 99" (Gateway names).
  `fgfs-mga --ramp` starts at "New Ramp Start 97" (the tie-down nearest the terminal; `RAMP_SPOT` in the config),
  `fgfs-mga --ramp=GA1` at another. The launcher window's Location page should list them as parking spots too (checked on the board).
- Tower/CTAF 124.55, ground 121.175, AWOS 119.425 (they match AirNav, Dec 2026), so `fgfs-mga` tunes COM1 to
  124.55, COM2 to ground 121.175 and COM2's standby side to the AWOS (flip to listen: FlightGear repeats it nonstop), and Red Griffin ATC finds a tower. The source also lists Atlanta Approach (124.2, 119.6);
  the converter leaves those rows out (`LEAVE_OUT_ROWS`), because Red Griffin then sends every arrival to Atlanta and
  its tower refuses landings from pilots who called the tower (bench test `tests/bench/check-rgatc.sh`, Dec 31 2026).
  Real tower hours: Mon-Thu 0700-1800, Fri 0800-1200 local, CTAF 124.55 otherwise (add-on
  `launcher/addons/mga-tower-hours` closes Red Griffin's tower on those hours).

How FlightGear uses it: `NavData/apt/fgfs-mga-KEZM.dat` replaces fgdata's KEZM entry (same runway, within 5 m), and
because that file's folder is first in the scenery list, FlightGear reads KEZM's `groundnet.xml` and `twr.xml` from
here and does not look further for KEZM files (TerraSync has no KEZM ground network; the ILS comes from nav.dat).
The first start after installing rebuilds FlightGear's navigation cache once (a minute or two on the ROCK 5B).

Ramp spots are joined to the nearest taxiway with a straight line across the ramp (16 to 64 m). Taxi lines and spot
positions are the Gateway author's; they were not checked against the airport diagram here.

Regenerate after changing the source: `python3 world/airports/aptdat_to_fg.py world/airports/source/KEZM.apt.dat KEZM world/airports/scenery`.
Undo: `bash install.sh --undo`, or delete `~/.fgfs/fgfs-mga-scenery` (fgfs-mga then leaves it out of the scenery list).

## The taxiways and ramps on the ground (pavement_overlay.py, Jan 2 2027)

The ground FlightGear draws at KEZM is TerraSync's `Terrain/w090n30/w084n32/KEZM.btg.gz`, built on 2013-10-18 from
the 2013 data (board, Jan 2 2027: 25,875 bytes, sha256 0ea83aec...). It has one parallel taxiway about 32 m west of
the FAA's taxiway A and one connector; no B, no C, D, E or G, no ramps, no T-hangar lanes. FlightGear builds that
ground once on its servers, so the newer airport file can't change it.

`pavement_overlay.py` adds the real layout on top, as one model in `~/.fgfs/fgfs-mga-scenery/Objects/w090n30/w084n32/`:

- every asphalt and concrete area of the airport file (67 at KEZM: taxiways A to H, the terminal apron, the south
  ramp, the T-hangar lanes), with curves and holes, in FlightGear's own runway textures (copied from fgdata);
- every painted line (176: yellow centerlines and lead-ins, hold-short bars, edge lines, white ramp lines);
- the 32 taxiway signs, as FlightGear's own `OBJECT_SIGN` lines in the tile's STG file (between the markers
  `# fgfs-mga airport overlay begin/end`, other lines kept);
- grass over the pieces of the 2013 taxiway that lie off the real pavement.

Each point sits on FlightGear's own terrain (`fgelev`), 6 cm up for pavement and 9 cm for lines (no flicker on the
cloud bench at 150 m or 1.5 km). FlightGear's line effect (`Effects/lfeat`) crashed FlightGear 2024.1.7 on a model,
so the model uses the default effect. The launcher makes it on the first flight after the KEZM tile is downloaded,
then only when the airport file, the 2013 ground or the tool change (`--if-needed`). With no tile yet it makes
nothing and says so. Take it away:
`python3 ~/.local/share/fgfs-mga/airports/pavement_overlay.py remove KEZM --out ~/.fgfs/fgfs-mga-scenery`
