# Rollback

Pick the point to return to, then either revert (keeps history, safe on a shared `main`) or check out a branch at that point.

| Point | Commit | What it is |
|---|---|---|
| Before checklists and student logbook | parent of the `checklists-logbook` merge (or close the draft PR) | Removes the seven written checklists, run-time tie pruning, `mga-logbook`, `--pilot` and `fgfs-mga logbook` |
| Before the docs files | parent of the commit that added this file | Documentation only; removing it changes no code |
| Before the 2026-12-17 launcher round | `20e08ae` | `main` before Panel Studio and the launcher sound test / Demos patch |
| End of 2026-12-13 work | `603ec5f` | `main` before 2026-12-16 |
| Before the 2026-12-13 PR merges | `1739d38` | 2026-12-12 merge |
| 2026-12-10 checkpoint | `e21dff0` | Carrier respawn fix |

## Undo a single merged PR
The PRs were squash-merged, so each is one commit:
```
git revert <commit>   # #12 5b2ed52, #13 dbc44c9, #14 bc5e8eb
```

## Undo the 2026-12-17 launcher round
- Launcher sound test and Demos patch (one commit): `git revert <commit>` (the commit after the Panel Studio merge).
- Panel Studio merge: `git revert -m 1 <merge commit>` (keeps the branch history; `panel-studio/` is removed from `main`).
- On the board: reinstall the older launcher with `bash launcher/install-fgfs-mga.sh --undo` (one undo step per install). If the FlightGear patch was applied, `patch -R -p1 < flightgear-2024.1.7/flightgear-launcher-demos-sound-test.patch` in the source tree and rebuild.

## Look at an older state without changing `main`
```
git switch -c rollback-check <commit>
```

## Return `main` to an older state
Prefer `git revert <commit>..HEAD` over a reset. A reset plus force-push rewrites shared history and needs an explicit OK.

## Undo the checklists and student logbook on the board
After `bash install.sh` from the `checklists-logbook` branch:
```
bash install.sh --undo   # puts back the files that install replaced; files it created
                         # (the mga-logbook add-on, the new checklists) move into the backup folder
```
Your Logbook data (`~/.fgfs/Export/Addons/org.flightgear.addons.logbook/logbook.sqlite`) is never written by these changes. Flights logged with `--pilot` keep that name in their Callsign column.
