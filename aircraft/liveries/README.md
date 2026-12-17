# MGA liveries for the FGAddon stand-ins (fleet round 4, 2026-12-17)

MGA Aviation paint for two FGAddon aircraft the fleet uses as stand-ins: the **Zlin 50 LX** (`fgfs-mga zlin`)
and the **Cessna 182S** (`fgfs-mga c182`, standing in for MGA's 182Q). Same palette as the Warrior's MGA livery:
purple #633393, dark purple #42337E, gray #B0B6BB. No MGA logo or seal.

| Aircraft | Scheme | Registration |
|---|---|---|
| Zlin-50lx | white, dark purple cheat line with a purple pinstripe, gray belly, purple wing and stabiliser tips and wheel spats | the Zlin's own registration model (Zlin menu > Immatriculation; stock shows your callsign or F-HLBL) |
| c182s | the factory swoosh (from the stock Default paint) in MGA dark purple and purple on white | the c182s's own registration model |

`N0MGA` in the livery name is the fleet's fictional registration (N-numbers cannot start with 0).

- `install-mga-liveries.sh [AIRCRAFT_DIR]` copies `built/` into `~/.fgfs/Aircraft/<plane>/Models/Liveries/`
  (only `MGA-N0MGA.*` files; older copies backed up to `~/.fgfs/livery-backups/`). `--undo` puts the last backup back
  or removes the files. A plane that isn't installed is skipped.
- `fgfs-mga` picks this livery by itself for any aircraft folder that has `Models/Liveries/MGA-N0MGA.xml`, unless you
  pass your own `--prop:/sim/model/livery/...`. In the sim: aircraft menu > Select Livery.
- `tools/make_mga_liveries.py AIRCRAFT_ROOT OUT` rebuilds `built/` from the stock FGAddon textures (numpy + Pillow).
  The textures are derived from the GPL FGAddon paint (Zlin: Laurent Hayvel, Emmanuel Baranger; c182s: the c182s team).
- Checked in FlightGear 2024.1.7 (cloud bench, Xvfb, PHNL, noon): both liveries load by name and show on the model
  from both sides (`insim-mga-liveries.jpg`, Zlin on top, 182S below). The bench draws no ground with software
  graphics, so the planes look like they float; that is the bench, not the models.
- Tests: `tests/test_liveries_built.py` (pytest).
