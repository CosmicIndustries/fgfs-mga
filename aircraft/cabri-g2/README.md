# Guimbal Cabri G2 flight model on the R22 airframe (fleet round 4, 2026-12-17)

MGA flies three Cabri G2s. FlightGear has no Cabri model, and `fgfs-mga cabri` used to open the plain R22.
This is a Cabri G2 flight model (YASim) that keeps the FGAddon R22's cockpit, exterior and systems.

| | Cabri G2 (this model) | R22 Beta II (stock) | Source |
|---|---|---|---|
| Main rotor | 7.20 m, 3 blades, articulated, **clockwise** seen from above | 7.67 m, 2 blades, teetering, counter-clockwise | EASA TCDS Cabri G2 |
| Rotor speed | 530 rpm (100 %) | 530 rpm | TCDS |
| Tail rotor | shrouded, 0.60 m, 7 blades, in the fin on the centre line | open, 1.07 m, 2 blades | TCDS |
| Engine | O-360-J2A, 145 hp continuous | O-360, 125 hp in this FDM | TCDS |
| Weights | 945 lb empty, 1,543 lb gross | 855 / 1,370 lb | Guimbal spec sheet 2024, TCDS |
| Fuel | one 170 L (45 US gal) tank | 19.2 + 10.5 gal | TCDS |

- The real quirk is kept: the Cabri's rotor turns the other way from a Robinson's, so you hold **right** pedal in the
  hover, not left. Pedal directions themselves are unchanged (left pedal yaws left).
- Estimated, not published: blade mass and chord, fenestron rpm and exact position, cyclic travel (the R22's).
  The CG stays where the R22's ballast puts it; the Cabri's loading graph is not modelled.
- Still the R22's 3D model: two blades are drawn and there is no fenestron. A real Cabri model needs a scan.
- `install-cabri.sh [AIRCRAFT_DIR]` builds `Cabri-G2.xml` and `Cabri-G2-set.xml` from the installed R22 with
  `tools/make_cabri.py` (stdlib python) and writes only those two files into the R22 folder (older copies backed up to
  `~/.fgfs/cosmic-backups/`). `--undo` removes them or restores the backup. Then `fgfs-mga cabri`; `fgfs-mga r22` is
  still the R22. Without the Cabri files, `cabri` falls back to the R22 as before.
- `built/R22/` is the output for FGAddon R22 r21935 (the file the board has may differ; the installer builds from it).

## Tests (2026-12-17)
- `tests/test_cabri_built.py` (pytest): rotor, fenestron, pedals, power, fuel and the set-file include.
- Cloud bench (FlightGear 2024.1.7 x86_64, PHNL): loads with no errors, gross weight and tank read right, the R22's
  autostart spins the rotor to 529.5 rpm.
- Not flown yet. On the cloud bench the YASim helicopters break up at lift-off and in in-air starts, **the stock R22
  as well**, so the bench can't judge helicopter handling. `tests/hover_check.py` (lift-off at gross, yaw with pedals
  neutral) and `tests/air_check.sh` are ready for the board's 2-minute check through `fgfs-mga cabri`.
