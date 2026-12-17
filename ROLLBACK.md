# Rollback

Pick the point to return to, then either revert (keeps history, safe on a shared `main`) or check out a branch at that point.

| Point | Commit | What it is |
|---|---|---|
| Before the strict jet criteria | `20e08ae` | `main` before branch `test/strict-jet-criteria`; reverting that branch's commit restores the old checks |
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
