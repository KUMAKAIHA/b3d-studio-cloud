# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 05:00 CST

## MILESTONE 91: the slicing engine is in the module, not just implied by the GUI

The actual use case is slicing, so checked whether the engine is present rather than
trusting that a working GUI means a working slicer:

```
bambustudio.wasm                    64,009,438 bytes

strings in the module:
  slic3r          349
  GCode           221
  PrintConfig      34
  SLAPrint         28
  TriangleMesh     45

resources/profiles/      present
resources/b3d-bundle/    present   (the vendor preset bundle the worker serves)
```

So the wasm is not a viewer: the slicing code, the config system and the mesh engine
are all inside it, and the profile data they need is shipped alongside.

### What this does and does not establish

| Claim | Status |
|---|---|
| the engine is compiled in | **verified by strings** |
| profile/bundle data present | verified by listing |
| a slice actually completes and yields G-code | **not yet run** |

The last one needs a model loaded and the slice command issued through the UI — a
drivable next step, distinct from "the binary contains the code".

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — GUI driven through five wizard steps |
| official source transpiled | done |
| official closed plugin (server) | done, 10 core commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| slice engine | present in the module; not yet run end to end |
| login | flow reaches the printer step; ticket shape verified |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
1. Wait for the wasm Release, then `switch-to-release.sh`, then
   `accept-b3dcloud.sh` must print READY.
2. Drive a slice through the UI to move "engine present" to "engine works".

## BLOCKED
Real account sign-in — needs an account, not a technical step.