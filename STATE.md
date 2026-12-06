# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 10:35 CST

## MILESTONE 105: holding still while the bundle builds

The wasm run has been in `Build` since 21:48:38 — about 47 minutes at last check,
which is inside the expected ~50 but near it.

```
Set up job               completed  21:47:27
Free disk space          completed  21:48:36
checkout (slicers.wasm)  completed  21:48:36
checkout (this repo)     completed  21:48:38
Overlay our wasm patches completed  21:48:38
Build                    in_progress 21:48:38   <- 47 min
Package the site         pending
Publish Release          pending
```

### The discipline this round

This is the third attempt at the same bundle, because earlier rounds changed
`wasm-bridge/` while a build was running. `check-build-sync.sh` now reports it is in
sync, which means: **do not touch wasm sources until this finishes.**

So this round does not change wasm code, however small the improvement looks. Every
touch costs another 50 minutes.

### What was verified instead

```
production   Up (healthy)   healthz=200
cloud        version -> "02.09.02.50"   host -> "https://bambulab.cn"
ready log    session ready (server_connected=0), no timeouts
```

The deployment is in its best state so far: gated deploy, no crash loop, cloud
answering immediately.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed via the gated pipeline, healthy |
| official source transpiled | done |
| official closed plugin (server) | done, answers immediately |
| multi-account isolation | done, verified with live sessions |
| low memory | done, 8 concurrent users ~12 MB |
| CI -> Docker image | done, deploy validates before replacing |
| mount-free delivery | done, rehearsed |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | Build running 47 min, do not disturb |

## Next Action
Wait for Package + Publish. Then `switch-to-release.sh` and `accept-b3dcloud.sh`.

## BLOCKED
Real account sign-in; one human file-pick for slicing.