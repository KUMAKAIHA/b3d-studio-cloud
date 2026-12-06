# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 14:30 CST

## MILESTONE 119: confirmed the runner is alive, not a stuck API record

The run has shown `in_progress` with a frozen `updated_at` since 21:47. That shape is
ambiguous — it looks the same as a job whose runner died and whose status never settled.

```
runner_name        GitHub Actions 1000000257     <- a runner is assigned and executing
run started        21:47:23
now                22:49:54
elapsed            62 minutes
job timeout        350 minutes        -> ~288 remaining
```

A runner name is the piece of evidence that distinguishes "working" from "stale record".
Combined with the earlier finding that `updated_at` only moves at step boundaries, the
job is running the Build step and has not finished it yet.

### The budget, restated

| | |
|---|---|
| elapsed | 62 min |
| low estimate (4 cores vs 24) | ~360 min |
| job timeout | 350 min |
| remaining | 288 min |

The low estimate still slightly exceeds the timeout. So the outcome is genuinely open:
it may complete at ~300 minutes, or it may be killed at 350. Nothing to do but watch,
and the fallback is understood if it dies.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable over hours |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle, no drift |
| CI -> Docker image | green |
| CI -> wasm bundle | Build 62 min of ~360; runner confirmed alive |
| fallback on 202 | patched, not faster |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | waiting |

## Next Action
Watch. At ~340 minutes, decide whether to let it be killed or start the 202 build.

## BLOCKED
Real account sign-in; one human file-pick for slicing.