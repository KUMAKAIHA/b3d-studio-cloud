# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 22:35 CST

## MILESTONE 143: the compression did not break anything, proven by rerunning the whole flow

Turning on gzip changes how the .data pack reaches the browser. Emscripten reads that pack
to populate MEMFS, so a decompression problem would break the app completely — worth
checking rather than assuming.

Ran `deploy/e2e-ui.mjs` from a clean browser against the compressed deployment:

```
welcome -> ok      region -> ok       next -> ok
agree   -> ok      printer -> ok      finish -> ok
memfs bytes 1309
new project {"sent":true,"frame":1}
open model  {"sent":true,"frame":1}
state {"canvases":36}
shot e2e.png
```

and the screenshot is identical to the pre-compression one: **152 layers, 1.22 m, 3.69 g,
10m37s**, cube on the plate, preview tab. Same sha256, in fact — the render is byte-for-byte
the same.

So: 163 MB instead of 432 MB, and the same result.

### Why this needed its own round

A payload optimization that silently breaks MEMFS would show up as a blank canvas, and the
console errors that accompany normal operation (151 `GetPalette` asserts) would still be
there — that noise would mask a real failure to anyone glancing at the log. The only
reliable check was the full flow plus the screenshot.

### The complete measures now

| Property | Value | How |
|---|---|---|
| first-load payload | **163.0 MB** (was 431.9) | `curl -w %{size_download}` per asset |
| idle memory | 52 MB, 2 processes | `/proc/<pid>/status` |
| 8 concurrent | 479 MB RSS, returns to 52 | same, after closing |
| slice result | 152 layers, 1.22 m, 10m37s | screenshot |
| end-to-end flow | passes | `deploy/e2e-ui.mjs` |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible, re-verified after the payload change |
| first-load payload | 163 MB, down from 432 (62%) |
| acceptance baseline | 16 owned symbols missing; target 0 |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 52 MB idle, exact reclamation |
| CI -> wasm bundle | run 47714180209 in progress (~79 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the bundle.

## BLOCKED
A real ticket or a real account for sign-in.