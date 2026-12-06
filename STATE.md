# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 09:15 CST

## MILESTONE 23: fourth CI defect — LINK_DEPENDS

Read the comment at `CMakeLists.txt:617` before trusting the previous fix:

```
# A changed --pre-js or page template relinks (CMake does not see them otherwise).
set_property(TARGET bambu_app APPEND PROPERTY LINK_DEPENDS
  ".../printer-link/lan-printer-link.js" ".../template.html" ...)
```

Adding `--pre-js b3d-cloud.js` alone is not enough: without a matching
`LINK_DEPENDS` entry, editing that file does not relink, so the emitted
`bambustudio.js` can keep the old pre-js set. The workflow now patches both.

Also checked: the `--pre-js .../lan-printer-link.js` marker occurs **twice**
(lines 612 and 620). `replace(..., 1)` hits line 612 — the `target_link_options`
line, which is the one that matters — so a single replacement is correct, not a
missing patch.

## Three consecutive CI defects, all in the "it copied, so it works" family

| # | Defect | Symptom if shipped |
|---|---|---|
| 1 | bundle built from a pre-`extern "C"` tree | 0 cloud symbols in wasm |
| 2 | `b3d-cloud.js` copied but never `--pre-js` | page never defines `B3DCloud` |
| 3 | `--pre-js` added but no `LINK_DEPENDS` | edits to the bridge do not relink |

Each one is invisible in a green pipeline and only shows up when you ask "what is
actually inside the artefact". That is why `accept-release.sh` exists.

## Runs cancelled this session

| Run | sha | Missing |
|---|---|---|
| 47693779409 | bd857ea | extern "C" |
| 47697498313 | 5247039 | --pre-js |
| 47697631195 | 0156900 | LINK_DEPENDS |
| **47697743314** | **680a3de** | **all three present** |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | working |
| official source transpiled | working |
| official closed plugin (server) | working, 10 commands |
| multi-account isolation | working |
| low memory | working, ~7 MB PSS/session |
| CI -> Docker image | working |
| GUI drives the cloud path | run 47697743314 in progress |

## Next
Run `47697743314` -> Release -> `bash /opt/accept-release.sh` must print
**READY** -> deploy -> UI probe shows no
`can not find function bambu_network_*`.

## Blocked
Human sign-in.
