# mga-logbook: the Logbook set up for MGA students

A small FlightGear add-on that works with the FlightGear Logbook add-on
(`org.flightgear.addons.logbook`, v2.1.0). It changes no logbook data and none of the
Logbook's files.

- **Pilot name.** `fgfs-mga --pilot NAME` (or `PILOT="NAME"` in `~/.config/fgfs-mga/config`)
  starts FlightGear with `--callsign=NAME`. The Logbook records the callsign with every
  flight, and this add-on turns on the Logbook's Callsign column so the name shows. The
  callsign is also what ATC add-ons say and what multiplayer shows (first 7 characters).
  A `--callsign=` given by hand wins.
- **Aircraft type.** The Logbook files each flight as single-engine, multi-engine, helicopter,
  turboprop ... from the aircraft's tags. Fleet aircraft whose files carry none of the tags it
  reads (the Zlin, the 182RG and the Ag-Cat among them) would land in "others"; this add-on
  adds the right ones before the Logbook reads them. An aircraft that already has them is left
  alone. `/sim/mga-logbook/added-tags` shows what was added.
- **Home base.** KEZM (Heart of Georgia Regional, Eastman) by default, or `HOME_BASE=` in the
  config. `fgfs-mga logbook` uses it.

## Totals

```
fgfs-mga logbook                    # everyone (or PILOT from the config)
fgfs-mga logbook --pilot NAME       # one student
fgfs-mga logbook --all --home KMCN  # another home base
```

prints flights, hours (day, night, instrument), landings and crashes; flights from the home
base and landings at it; and hours by aircraft type and by aircraft. It opens
`~/.fgfs/Export/Addons/org.flightgear.addons.logbook/logbook.sqlite` read-only.

fgfs-mga loads this add-on before the Logbook. When FlightGear's own launcher window loads the
Logbook first, the Callsign column turns on at the next start.
