# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 15:30 CST

## MILESTONE 123: the disk premise, checked and left alone

`build.sh` header says "about 40 GB free in <work dir>". The workflow's `Free disk
space` step frees a few directories and then:

```sh
df -h /          # prints, does not assert
```

So if the runner has less than the build needs, the failure would appear mid-compile as
something unhelpful (a truncated include, a write error) rather than as "not enough
disk".

### Why I am not adding an assertion now

| Consideration | |
|---|---|
| the current run | would not be affected — it is already past that step |
| a new assertion | would only help a *future* run |
| the cost | one more wasm.yml edit; the last two were verification-only and harmless, but each edit is still a chance to break something |
| evidence it is needed | none yet — no run has failed on disk |

Adding a guard against a failure that has never happened, while a 6-hour build is
running, is the wrong order. If the build dies with a disk-shaped error, that is the
moment to add the check, and the error itself will say so.

Recording the risk instead of acting on it — the difference from the last several
rounds, where the risks I found were live.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| acceptance script | run correctly: NOT-READY 3/2, protocol check passing |
| CI -> wasm bundle | Build ~69 min of ~360 |
| disk premise | 40 GB needed, not asserted; risk recorded, not pre-emptively fixed |
| **GUI drives the cloud path** | waiting |

## Next Action
Wait for the build. If it fails, read the first error before assuming the approach is wrong.

## BLOCKED
Real account sign-in; one human file-pick for slicing.