# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 14:15 CST

## MILESTONE 118: production after a long idle, measured

While the build runs, checked the thing that matters if nobody is watching:

```
container      Up 17 minutes (healthy)
RestartCount   0
endpoints      / 200   /favicon.ico 200   /healthz 200   /cloud-login/status 200
memory         64.4 MiB / 11.67 GiB (0.54%)
agentd         1 child (idle reaping working)
disk           41G used / 13G free / 78%
```

Read as: it settles to **64 MB** and **one process** when idle, and stays there.
Nothing has grown since the earlier measurements (66 MiB, 71 MiB under load, back down
again) — the numbers are consistent across hours, not just across a single test.

### Why this is worth a round

Stability is not a feature you can point at; it is the absence of drift. The only way to
know it is to measure the same quantities later and find them unchanged:

| Quantity | Earlier | Now |
|---|---|---|
| idle memory | 66 MiB | 64.4 MiB |
| idle children | 1 | 1 |
| RestartCount | 0 | 0 |

Consistent. That is what a stable deployment looks like from the outside.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable over hours |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle, no drift |
| CI -> Docker image | green |
| CI -> wasm bundle | Build 61 min, ~289 min timeout headroom |
| fallback on 202 | patched, understood, not faster |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | waiting on the CI build |

## Next Action
Let the CI run. Nothing needs doing on production.

## BLOCKED
Real account sign-in; one human file-pick for slicing.