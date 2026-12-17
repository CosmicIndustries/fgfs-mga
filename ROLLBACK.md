# Rollback

Pick the point to return to, then either revert (keeps history, safe on a shared `main`) or check out a branch at that point.

| Point | Commit | What it is |
|---|---|---|
| Before the docs files | parent of the commit that added this file | Documentation only; removing it changes no code |
| Before fleet round 4 | `c7ea0cb` | `main` after the cloud test bench, before liveries, Cabri G2 and launcher 1.4.1 |
| Before the 2026-12-17 cloud test bench | `82f0353` | `main` before `tests/bench/` and `bench-checks.yml` |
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

## Undo the 2026-12-17 cloud test bench
One commit adds `tests/bench/`, `.github/workflows/bench-checks.yml` and these doc entries: `git revert <commit>`. Nothing on the board uses it. To remove a bench from a cloud machine, delete `~/fgbench` (or the `BENCH` folder); apt packages it installed stay.

## Undo fleet round 4
- In git: `git revert <merge or squash commit of the fleet-round4 PR>` (or don't merge the PR).
- On the board: `bash aircraft/cabri-g2/install-cabri.sh --undo` and `bash aircraft/liveries/install-mga-liveries.sh --undo` (each restores its last backup or removes its own files; stock aircraft files were never touched). Launcher: `bash launcher/install-fgfs-mga.sh --undo`. For one flight without the new graphics: `fgfs-mga --aa 0 --no-shadows --no-trees`.

## Look at an older state without changing `main`
```
git switch -c rollback-check <commit>
```

## Return `main` to an older state
Prefer `git revert <commit>..HEAD` over a reset. A reset plus force-push rewrites shared history and needs an explicit OK.
