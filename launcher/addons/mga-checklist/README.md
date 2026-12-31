# mga-checklist: an in-flight checklist tied to each control

A FlightGear add-on. **Ctrl-K** (or the **Checklist** menu) shows a small window with the
aircraft's checklist while you fly.

- Lines tied to a control or gauge go **green by themselves** when you set it, and turn amber
  again if you move it back. The control's live state is shown on the right in blue
  (magnetos BOTH, mixture 100%, flaps 25 deg, oil 72 psi ...).
- White lines have no control behind them (look outside, brief passengers ...): click one to tick it.
- The highlighted line is the next one to do. `<` and `>` (or the menu) change checklist;
  when every line is done the footer names the next checklist.
- The add-on's tied checklist also replaces the aircraft's in `/sim/checklists`, so
  Help > Aircraft Checklists shows the same green and amber.

`fgfs-mga` loads it with the other add-ons; `install.sh` puts it in
`~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-checklist`.

## Aircraft

| Aircraft | File | Tied |
|---|---|---|
| PA28-161 Warrior II (160 hp) | `checklists/PA28-161-160.xml` | 141 of 202 lines check themselves, 174 show the control (28 of them need `aircraft/warrior-cockpit`) |
| Seneca II | `checklists/SenecaII.xml` | 44 of 85 lines check themselves, 54 show the control |
| Cessna 182S / 182T | the aircraft's own `c182s-checklists.xml` | already ties most lines; the window shows each tied line's control |
| Robinson R22 Beta II | `checklists/R22.xml` | written from the R22 POH, Section 4: 21 of 71 lines check themselves |
| Cessna R182 Skylane RG | `checklists/c182rg.xml` | written from the R182 POH normal procedures: 52 of 115 |
| Piper PA-18-150 Super Cub | `checklists/PA-18.xml` | written from the PA-18-150 Information Manual: 22 of 41 |
| Zlin Z-50 LX | `checklists/z50lx.xml` | Lycoming IO-540 operator's manual values: 28 of 52 |
| Cessna 337 Skymaster | `checklists/Cessna337.xml` | rear engine first, rear throttle leads: 39 of 66 |
| PZL M-18 Dromader | `checklists/Dromader.xml` | radial-engine practice, green-arc values: 21 of 45 |
| Grumman G-164 Ag-Cat | `checklists/G-164.xml` | radial-engine practice, green-arc values: 16 of 38 |

The last seven have no checklist of their own in FlightGear, so theirs are written in
`tools/authored.py` from the handbook named at the top of each file. Where no flight manual was
available (Zlin, 337, Dromader, Ag-Cat) the file says so, and an instructor or the aircraft's
own manual decides. The ties name the controls the FlightGear model reads; if the installed
version of a model has no such property, the add-on drops that tie 10 seconds after the
aircraft loads (or when the window first opens), logs which properties were missing, and the
line is ticked by hand. `/sim/mga-checklist/untied` counts them.

Any other aircraft uses its own checklist: lines the aircraft ties to a control go green by
themselves and show that control's value, the rest are ticked by hand. An aircraft with no
checklist says so.

To rebuild a tied file from the aircraft's own checklist (same words and order):

```
python3 tools/make-checklist.py pa28   ~/.fgfs/Aircraft/PA28/PA28-Checklists.xml    checklists/PA28-161-160.xml
python3 tools/make-checklist.py seneca ~/.fgfs/Aircraft/SenecaII/SenecaII-base.xml checklists/SenecaII.xml
python3 tools/make-checklist.py --authored checklists      # the seven written checklists
```

Each profile at the top of that script maps checklist lines to properties; add a rule there
to tie another item. A line that already has a `<condition>` or `<now>` keeps it. A new
aircraft is a new profile (or an entry in `tools/authored.py`) and a new
`checklists/<aircraft id>.xml` (the id is `/sim/aircraft`).

## From outside

Writing `/sim/mga-checklist/toggle` shows or hides the window and writing `1` or `-1` to
`/sim/mga-checklist/step` changes checklist (instructor panel, httpd).
