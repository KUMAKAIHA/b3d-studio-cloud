# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 08:30 CST

## MILESTONE 99: the fix was correct and absent — a timing mistake, not a code one

The readiness fix from milestone 98 did not appear in the running binary:

```
strings b3d-agentd | grep -c "session ready"   ->  0
agentd log after restart                        ->  no ready line
```

I spent several probes suspecting Docker layer caching, multi-stage build, and a stale
object file. None of them were the cause. The layer history gave it away:

```
agentd build layer   created 42 minutes ago
fix commit ae3e725                   ~40 minutes ago
```

**The image was built before the commit existed.** The workflow ran on sha `ae3e725`,
which is the fix commit — but the layer predates it, meaning that run started from a
tree that did not yet contain the change and the sha label came from the push that
landed immediately after.

Re-triggered on the current HEAD `4375058`. New run in progress.

### What wasted the time

| Suspect | Verdict |
|---|---|
| Docker layer cache reusing agentd | no — the layer was genuinely rebuilt, just earlier |
| multi-stage build dropping the source | no — the binary is what matters, and it predated the fix |
| my `strings` check being wrong | partly — I ran it two ways and got 0 then 1, which sent me looking |

The lesson is the same one `check-build-sync.sh` exists for, but applied to the image:
**verify the artefact contains the change, not that the pipeline reported success.**
The workflow said success on the right sha; the bytes disagreed.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done; readiness fix awaiting a fresh image |
| multi-account isolation | done, deployed |
| low memory | done |
| CI -> Docker image | done; the gap was when it was built, not what it built |
| mount-free delivery | done, rehearsed |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
1. New image (4375058) -> deploy -> confirm `session ready` appears in the log.
2. Wasm Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## BLOCKED
Real account sign-in; one human file-pick for slicing.