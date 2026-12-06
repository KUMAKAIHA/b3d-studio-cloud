# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 18:50 CST

## MILESTONE 60: verified the build is actually working, not stuck

The run's `updated_at` had not moved in 17 minutes, which looks like a hang. Checked
the step table instead of guessing:

```
Set up job                  completed  21:01:52
Free disk space             completed  21:01:53 -> 21:03:26
checkout (slicers.wasm)     completed  21:03:26
checkout (this repo)        completed  21:03:28
Overlay our wasm patches    completed  21:03:29
Build                       in_progress 21:03:29
Package the site            pending
Publish Release             pending
```

`Build` has been running 16 minutes. GitHub only bumps `updated_at` at step
boundaries, so a constantly-updating timestamp is not available — the step table is
the reliable signal. **Not stuck.**

This matters because two earlier rounds cancelled runs on suspicion; I wanted this
one to be cancelled on evidence if at all, and the evidence says let it run.

## Objective status

| Requirement | Status | Evidence |
|---|---|---|
| web BambuStudio on 211 | done | 5/5 endpoints, real client 162/164 ok |
| official source transpiled | done | wasm GUI, 37 canvases |
| official closed plugin (server) | done | 10 commands, plugin's own replies |
| multi-account isolation | done | 4 concurrent sessions, 4 processes |
| low memory | done | ~7 MB PSS; RSS is shared plugin text |
| CI -> Docker image | done | ghcr image live |
| mount-free delivery | done | rehearsed on a spare port |
| login | documented, 3 paths | A recommended |
| **GUI drives the cloud path** | run 47701277429, Build step | the one open item |

Every line except the last is measured rather than asserted. The last depends on one
artefact that is compiling.

## Next
Wait for Package + Publish, then `TAR=<asset> bash /opt/switch-to-release.sh`.
Its candidate phase is already proven, so a failure there points at the bundle.

## Blocked
Human sign-in.
