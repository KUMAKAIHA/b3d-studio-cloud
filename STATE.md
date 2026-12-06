# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 08:40 CST

## MILESTONE 21: the CI was building a pre-fix tree (again, and I caught it)

### What happened

Run `47693779409` was on sha `bd857ea`. The `extern "C"` fix that makes the cloud
symbols survive landed in `5247039` — **after** that run started. So that 50-minute
build would have produced a bundle with the same 0 cloud symbols as before.

Caught by checking the run's `head_sha` against the commit that actually contains
the fix, not by waiting for the build to finish and hoping.

```
HEAD                                5247039
extern "C" cloud functions in HEAD  31
old run head_sha                    bd857ea   <- before the fix
=> cancelled 47693779409
=> new run 47697498313 on 5247039
```

### A false alarm I had to clear first

`grep -c 'extern "C" b3d_cloud'` returned 0 and briefly looked like the fix was
lost. It was a pattern artefact: the declarations have aligned spacing
(`extern "C" bool        b3d_cloud_login`), so a single-space pattern misses them.
The correct check is the regex:

```
git show HEAD:wasm-bridge/lan_printer_agent.cpp | grep -cE 'extern "C" (bool|int|std::string).*b3d_cloud'
-> 31
```

### Reusable lesson

**Before trusting a long CI build, compare its `head_sha` with the commit that
contains the fix.** A 50-minute build on a stale tree looks identical to a
successful one until you inspect the artefact. This is the second time in this
project that a run was building pre-fix code.

## Current state of the objective

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | working (`https://192.168.100.211:8140/`) |
| official source transpiled | working (wasm GUI, 37 canvases) |
| official closed plugin, server side | working (10 commands) |
| multi-account isolation | working (process/dir/log per session) |
| low memory | working (~7 MB PSS/session) |
| CI -> Docker image | working |
| **GUI drives the cloud path** | waiting on run `47697498313` |

## Next
Run `47697498313` (on `5247039`) -> publishes `site.tar.gz` -> deploy with
`deploy-latest-release.sh` -> re-run the UI probe; the
`can not find function bambu_network_*` lines should be gone.

## Blocked
Human sign-in.
