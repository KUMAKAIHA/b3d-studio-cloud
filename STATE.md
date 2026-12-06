# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 13:40 CST

## MILESTONE 116: a second path to the bundle, on 8 cores instead of 4

The CI build is honest-ETA 5–6 hours against a 350-minute job timeout, so it may be
killed rather than fail. Rather than bet on one run, checked whether the build host
(202) can produce the same artefact — it has the incremental tree and 8 cores.

### Where that tree stands

```
stub already patched         60 x b3d_cloud in printer-link/lan_printer_agent.cpp
bridge file present          printer-link/b3d-cloud.js, 2668 bytes
CMakeLists patched           was 0, now 2 x b3d-cloud.js
produced js has the bridge   was 0, needs a relink to become non-zero
```

So the only thing missing was the CMake pre-js entry. Applied it there:

```
PASS  pre-js injected
PASS  LINK_DEPENDS injected
PASS  b3d-cloud.js appears :: 2x
PASS  pre-js before wrap flags
PASS  LINK_DEPENDS mentions it
wrote 39211 bytes to .../browser-build/CMakeLists.txt
RESULT: ALL-PASS
```

That is the same patch script the CI uses, reporting against the real file — not a
copy, and it re-read what it wrote.

### What this buys

| Path | Cores | Expected | Constraint |
|---|---|---|---|
| CI workflow | 4 | 5–6 h | 350-minute job timeout |
| build host 202 | 8 | ~2–3 h | none; it is my own machine |

The second path has no timeout and twice the parallelism. It also uses an incremental
tree that has already compiled most of the code once, which is where most of the
saving comes from.

### Not committed to it yet

A relink on 202 has failed before for environment reasons (emscripten regenerating its
sysroot ports, then an `emscripten_longjmp` mismatch). Those were resolved by doing the
build in a clean tree. So this is a *second* path, not a replacement: if the CI run
survives its timeout, that is still the better artefact because it comes from a clean
container. The 202 path is the fallback if the timeout hits.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy (stock bundle) |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | green |
| CI -> wasm bundle | Build running; timeout risk identified |
| fallback bundle path | **CMakeLists patched on 202**, relink not yet run |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | CI Build ~59 min; fallback ready to try |

## Next Action
Watch the CI run. If it approaches 350 minutes, start the 202 relink rather than
waiting for the kill.

## BLOCKED
Real account sign-in; one human file-pick for slicing.