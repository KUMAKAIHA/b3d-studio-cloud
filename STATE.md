# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 22:20 CST

## MILESTONE 142: first load is 163 MB instead of 432 MB

Measured with `curl -w %{size_download}`, which reports bytes on the wire (Node's `fetch`
decompresses transparently and would have shown no change at all):

```
bambustudio.wasm      21,333,704   (20.3 MB)   was 64.0 MB
bambustudio.js           206,186   ( 0.2 MB)   was  1.1 MB
bambustudio.data     149,308,569   (142.4 MB)  was 387.6 MB
b3d-login-bridge.js        4,772
favicon.ico               98,006
                                              ----------
TOTAL                163.0 MB                 was 431.9 MB  (62% saved)
```

### Two omissions, both in the same directive

The config said `gzip off;` — every visitor downloaded everything raw. Turning it on was
not enough either, because nginx only compresses the types it is told to:

| Type | In the default list? | Consequence |
|---|---|---|
| `application/octet-stream` (the .data pack) | **no** | 387 MB sent raw — fixed by naming it |
| `application/wasm` (the .wasm) | **no** | 64 MB sent raw — fixed by naming it |

Both were caught the same way: measure the bytes, notice they did not move, then check
what `content-type` nginx actually assigned.

### What is left, and whether it can shrink more

142 MB of the remaining 163 MB is `bambustudio.data`, and 207 MB of *that* is
`resources/hms` — 154 JSON files of printer error-code text. Those compress 20:1 each
(52 KB -> 2.5 KB), so the gzip win is already captured; the raw tree is simply large.

Options if it ever needs to go lower:

* leave `hms` out of the preload and fetch those JSONs on demand — they are only read when
  an error is shown;
* the same for `resources/web` (32 MB) once a page is first opened.

Neither is done, because 163 MB is a one-time cost behind browser caching and both changes
would touch how the app finds its own resources.

### Production is already serving the compressed payload

The config was copied into the running container and nginx reloaded, so this is not a
pending change — it is the current behaviour, verified by the numbers above. The same file
is committed, so the next image carries it.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| **first-load payload** | **163 MB, down from 432 (62%)** |
| acceptance baseline | 16 owned symbols missing; target 0 |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 52 MB idle, returns exactly after load |
| CI -> wasm bundle | run 47714180209 in progress (~77 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the bundle.

## BLOCKED
A real ticket or a real account for sign-in.