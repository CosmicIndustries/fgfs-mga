# PA28-181-MGA FDM overlay

The following files are derived from the FGMEMBERS PA28-Warrior aircraft package:

- `PA28-181-MGA.xml` is based on `PA28-161-180.xml`.
- `Systems/pa28-fcs-mga.xml` is based on `Systems/pa28-fcs.xml`.

Upstream project: https://github.com/FGMEMBERS/PA28-Warrior  
Original author: Joshua Davidson (Octal450)  
License: GPL-2.0 (see the upstream repository's LICENSE file).

The MGA variant changes the FDM identifier and selects the separate Archer FCS. The Archer FCS sets aileron travel to 25 degrees up and 12.5 degrees down, matching the PA-28-181 Archer III control-travel entry in FAA Type Certificate Data Sheet 2A13, section XV-B. The remaining PA28 aerodynamic, mass-balance, engine, and systems files are supplied by the installed base PA28 package and are not duplicated here.
