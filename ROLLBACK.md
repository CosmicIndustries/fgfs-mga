# Rollback

Pick the point to return to, then either revert (keeps history, safe on a shared `main`) or check out a branch at that point.

| Point | Commit | What it is |
|---|---|---|
| Before the FDLAS add-on (branch `fdlas-phase1`) | `20e08ae` | Docs-files commit on `main` |
| Before the docs files | parent of the commit that added this file | Documentation only; removing it changes no code |
| End of 2026-12-13 work | `603ec5f` | `main` before 2026-12-16 |
| Before the 2026-12-13 PR merges | `1739d38` | 2026-12-12 merge |
| 2026-12-10 checkpoint | `e21dff0` | Carrier respawn fix |

## Undo a single merged PR
The PRs were squash-merged, so each is one commit:
```
git revert <commit>   # #12 5b2ed52, #13 dbc44c9, #14 bc5e8eb
```

## Look at an older state without changing `main`
```
git switch -c rollback-check <commit>
```

## Return `main` to an older state
Prefer `git revert <commit>..HEAD` over a reset. A reset plus force-push rewrites shared history and needs an explicit OK.

## FDLAS add-on (branch `fdlas-phase1`)
Before merge: delete the branch. After a merge: `git revert <merge commit>`, then `bash launcher/build.sh`.
On the board, without reverting: drop `mga-fdlas` from `ADDONS` in `~/.config/fgfs-mga/config` (or run `fgfs-mga --addons "..."` without it), or remove `~/.fgfs/FlightGear-2024.1-Addons-MGA/mga-fdlas/`; `bash install.sh --undo` also removes the files the last install created. Recordings in `~/.fgfs/Export/fdlas/` are left alone.
