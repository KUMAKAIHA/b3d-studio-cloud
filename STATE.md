# Long-run behaviour: one hour and a half of uptime, nothing grew

A leak that shows up over hours would not appear in a burst test. The container has been
up for a while, so the numbers are worth recording as a baseline.

## Measured

```
agentd processes      1
parent uptime         5469 s  (~1 h 31 min)
parent RSS            52,996 KB  (52 MB)
session directories   88
agents dir total      2.0 MB
```

## Read against the earlier burst test

| Condition | Processes | RSS |
|---|---|---|
| idle, fresh start | 1–2 | 52 MB |
| 8 concurrent sessions | 10 | 479 MB |
| after closing them | 2 | 52 MB |
| **1.5 hours later, no users** | **1** | **52 MB** |

The last row is the one that matters: after everything that happened with this container —
many browser sessions, probes, config reloads — it sits at exactly the baseline it started
from.

## The session directories

88 directories at 2.0 MB total, so ~23 KB each. They accumulate as `sNNNNNN` but are reused:
the allocator takes the first empty one (`agentd.cpp:778`), which is why 88 directories cost
2 MB rather than growing without bound.

## Caveat, stated plainly

This is one sample at one point in time, not a trend. It rules out a fast leak and is
consistent with none, but a slow one over days would not show here. What would: sampling the
same numbers daily. The command is in `deploy/dev/measure-mem.js`.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible, portable |
| official closed plugin (server) | done, re-verified |
| multi-account isolation | measured |
| **low memory over 1.5 h** | **1 process, 52 MB, unchanged** |
| first-load payload | 163 MB, down from 432 |
| acceptance gate | symbol count, parse cross-checked |
| CI -> Docker image | green, hash asserted, gzip proven |
| CI -> wasm bundle | run started 00:34Z, ~18 min of ~90 |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run (~02:04Z).

## BLOCKED
A real ticket or a real account for sign-in.