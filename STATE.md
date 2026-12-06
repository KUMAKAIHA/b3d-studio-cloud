# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 11:30 CST

## MILESTONE 31: sixth defect — wrong wasm call convention in the bridge

My `b3d-cloud.js` delivered events like this:

```js
Module._b3d_lan_incoming(p);
_free(p);
```

The official page bridge in this same build does:

```js
if (!Module.wxCall || !Module.wxCall('_b3d_lan_incoming', [p], { free: [0] }))
    Module._free(p);
```

`Module.wxCall` is the wx-wasm port's call convention: it routes through the port's
dispatch and takes explicit ownership of the argument (`free: [0]`). A bare
`Module._fn()` is a different contract — it may work for exports that take a
number, but the port's own code never does it that way, and memory ownership is
left to the caller. With the wrong form the event either never arrives or the
buffer is double-freed.

Fixed to mirror `lan-printer-link.js` exactly.

### How it was found

Not by a failing run — by reading how the neighbouring file calls in before
trusting my own version. That is cheaper than a 50-minute build plus a browser
session to discover the callback silently never fires.

## Six defects so far, all silent by default

| # | Defect | How it would have failed |
|---|---|---|
| 1 | pre-`extern "C"` tree | 0 cloud symbols |
| 2 | js copied, no `--pre-js` | page has no `B3DCloud` |
| 3 | no `LINK_DEPENDS` | edits never relink |
| 4 | heredoc ate `${...}` | patch no-ops, exit 0 |
| 5 | edited a temp copy | ALL-PASS, file unchanged |
| 6 | `Module._fn()` instead of `wxCall` | cloud events never reach the app |

## Symbol model, confirmed by inspection

```
wasm magic ok, WebAssembly.Module valid, 92 exports
b3d exports: b3d_bundle_slots_addr, b3d_lan_incoming, b3d_lan_camera_frame,
             b3d_lan_camera_size, b3d_door_call, b3d_door_now
```

`b3d_cloud_*` is correctly **absent** from exports: it is reached by `dlsym` on
the stub handle. Counting exports would be the wrong acceptance criterion;
counting strings in the binary is the right one.

## Runs

| Run | sha | Why |
|---|---|---|
| 47698062110 | f3d68b9 | cancelled: bridge used the wrong call convention |
| **47698865839** | **25a1f55** | building, six fixes in |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| GUI drives the cloud path | waiting on run 47698865839 |

## Next
Release -> `switch-to-release.sh` (acceptance READY x4 -> boot on 8142 ->
verify -> replace production).

## Blocked
Human sign-in; sign-in page is behind Cloudflare (docs/LOGIN.md).
