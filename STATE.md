# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 12:20 CST

## MILESTONE 111: checked the history — this build has never once succeeded

Asked how long previous wasm builds took, expecting a baseline. Found the opposite:

```
total wasm runs        17
  cancelled            15
  failure               1
  success               0
```

**No wasm build has ever completed.** Every prior attempt was cancelled by me for a
defect I had found, and the one that was allowed to fail did.

### What that changes

Durations of the cancelled runs: 18–22 minutes each — they died when I interrupted
them, not because the compile stalled. The current run is at **56 minutes**, which is
longer than any of them by a wide margin. So it is doing real work past every point
where previous attempts were cut short.

But two things follow that I should say plainly rather than let the milestones imply:

1. **The pipeline is unproven end to end.** Overlay, Build, Package and Publish have
   never run to completion together. Any of them could fail for the first time now.
2. **The bundle has never existed.** Every acceptance test so far ran against the
   stock bundle, which is why they all said NOT READY. That is not evidence the
   patched one will be READY — it is absence of evidence either way.

### What is still reasonably established

| Claim | Basis |
|---|---|
| overlay lands in the right tree | the step passed, and the assertions I added will now prove it |
| CMakeLists gets the pre-js | verified locally against a real file, ALL-PASS |
| the stub compiles | it compiled locally (111 MB module, 92 exports, 29 cloud strings) |
| acceptance would recognise a good bundle | it recognises a bad one correctly |

The gap between "each piece verified in isolation" and "the assembly works" is exactly
where a 50-minute pipeline earns its keep, and this run is the first time it has been
given the chance.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy (stock bundle) |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | green |
| CI -> wasm bundle | **never completed; first real attempt is running** |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | Build 56 min, longest ever |

## Next Action
Wait. If Build fails, read the log for the first error rather than assuming the
approach is wrong — the pipeline has never reached Package, so failures there are
expected first-run problems, not verdicts.

## BLOCKED
Real account sign-in; one human file-pick for slicing.