# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 16:25 CST

## MILESTONE 50: lazy bridge confirmed — a page load costs nothing

The fix from last round was verified against the live deployment with one real
browser tab:

```
before (idle)        children=1
during page load     children=1
after (closed)       children=1

verdict: LAZY-OK: page load added no child at all
```

Compare with the measurement that motivated the change:

| | before the fix | after |
|---|---|---|
| one page load | 2 children | **1** |
| extra PSS per user | ~7 MB | **0** |

The remaining child is the parent process; a session child only appears once the
page actually issues a cloud command, and idle reaping removes it 120 s later.

## Memory model, measured end to end

| State | agentd children |
|---|---|
| idle, no tab | 1 |
| tab open, no cloud call | 1 |
| tab open, cloud call made | 2 |
| 120 s after the call | 1 |

That is the answer to "low memory": a visitor who only watches costs nothing, a
visitor actively using the cloud panel costs one extra process (~7 MB PSS), and it
returns to baseline on its own.

## Objective status

| Requirement | Status | Evidence |
|---|---|---|
| web BambuStudio on 211 | done | 4/4 endpoints 200, 13/13 app pages |
| official source transpiled | done | wasm GUI, 37 canvases |
| official closed plugin (server) | done | 10 commands, plugin's own replies |
| multi-account isolation | done | per-process, separate dirs and logs |
| low memory | done | measured above |
| CI -> Docker image | done | ghcr image live |
| mount-free delivery | done | anonymous volume only |
| login | documented; 3 paths, A recommended | LOGIN-LIMIT.md |
| GUI drives the cloud path | waiting | wasm run 47701277429 |

## Build

```
47701277429 @ bf1de89
  Overlay our wasm patches  success   21:03:29
  Build                     running   (~6 min in at last check)
  packaging guard armed: no resources -> the release fails
```

## Next
Release -> `switch-to-release.sh` -> `hasB3DCloud` must flip `undefined` -> `"function"`.

## Blocked
Human sign-in (any of the three documented paths).
