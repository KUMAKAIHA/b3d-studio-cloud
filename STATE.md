# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 21:15 CST

## MILESTONE 139: the wrap flags survive the patch, checked before the build arrives

The dlsym interception only works if the linker is told to redirect those three calls.
Checked the patched output rather than assuming:

```
b3d-cloud.js" "SHELL:--pre-js .../script-door/script-door.js" \
   -Wl,--wrap=dlopen,--wrap=dlsym,--wrap=dlclose
```

* quotes are paired (the milestone-125 defect is gone),
* `-Wl,--wrap=...` is its own argument, not glued to the previous one,
* **all three wrappers present**: `dlopen`, `dlsym`, `dlclose`.

So when the CI build produces its bundle, the symbol table will be consulted and the
wrapped calls will reach it. Without this, the table would exist and never be read — a
failure mode that would have looked like "the patch did nothing".

### The old tree on 202 still has the broken quotes

```
lan-printer-link.js "SHELL:--pre-js .../b3d-cloud.js"" "SHELL:--pre-js .../script-door.js"
                                                    ^^
```

That is the artefact of the pre-fix script. It does not affect CI (which checks out its
own copy of `cmake-sync-patch.py@aaf23f2`), but it is a reminder that the build host holds
a tree from before the fix — so anything measured *there* about linking would be stale.

### Three things must all be true for the cloud path to work

| Requirement | How it is satisfied | Verified |
|---|---|---|
| the stub is compiled into the bundle | `--pre-js`/`--js-library` pull it in | pre-js argument present |
| the linker redirects `dlsym` to the table | `-Wl,--wrap=dlsym` | **just checked** |
| the table holds the names the app asks for | 61 entries, 16 currently missing | compared both sides |

Two of the three are now verified by reading the constructed link line. The third is what
the build will demonstrate.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| acceptance baseline | 16 owned symbols missing; target 0 |
| **link flags for the stub** | **verified in the patched output** |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| CI -> wasm bundle | run 47714180209 in progress (~68 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait. When the bundle lands: switch, accept, run assert-stub-coverage (expect 16 -> 0).

## BLOCKED
A real ticket or a real account for sign-in.