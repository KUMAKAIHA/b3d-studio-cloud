# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 08:55 CST

## MILESTONE 22: third CI defect found before it cost another 50 minutes

### The defect: copying the JS does not include it

The overlay copied `b3d-cloud.js` into `printer-link/` and stopped there. But the
build only emits a JS file into `bambustudio.js` for scripts passed as `--pre-js`.
From `CMakeLists.txt:612`:

```
"SHELL:--pre-js .../printer-link/lan-printer-link.js"
"SHELL:--pre-js .../script-door/script-door.js"
```

`b3d-cloud.js` was in neither list, so the page would **never define `B3DCloud`**
and the C++ side would post into nothing — the same silent failure mode as before,
one layer deeper.

Fix: the workflow now injects the flag itself.

```python
marker = '--pre-js ${CMAKE_CURRENT_SOURCE_DIR}/printer-link/lan-printer-link.js'
add    = ' "SHELL:--pre-js ${CMAKE_CURRENT_SOURCE_DIR}/printer-link/b3d-cloud.js"'
```

Verified the layout first (`CMakeLists.txt:612` and `:620` both name
`lan-printer-link.js`), so the marker exists.

### Two stale builds cancelled this round

| Run | sha | Why cancelled |
|---|---|---|
| `47693779409` | `bd857ea` | before `extern "C"` — would emit 0 cloud symbols |
| `47697498313` | `5247039` | before `--pre-js` — page would have no `B3DCloud` |
| `47697631195` | `0156900` | **current**, has both fixes |

Cancelling two 50-minute builds is the point of checking `head_sha` against the
fix rather than trusting a green pipeline.

### Acceptance is scripted, not eyeballed

`deploy/accept-release.sh` answers one question when a `site.tar.gz` lands:

```
1. wasm size vs stock 64,009,438
2. b3d_cloud symbols in the wasm   (stock = 0)
3. cloud entry points reachable from the JS
4. verdict: READY / NOT READY
```

Baseline against the currently deployed bundle: **0** — confirming it is the
stock stub, exactly as diagnosed.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | working |
| official source transpiled | working |
| official closed plugin (server) | working, 10 commands |
| multi-account isolation | working |
| low memory | working, ~7 MB PSS/session |
| CI -> Docker image | working |
| **GUI drives the cloud path** | run `47697631195` in progress |

## Next
`47697631195` -> Release -> `bash /opt/accept-release.sh` must print READY ->
`deploy-latest-release.sh` -> UI probe: the
`can not find function bambu_network_*` lines gone.

## Blocked
Human sign-in.
