# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 11:15 CST

## MILESTONE 30: the patched wasm is structurally valid, and the symbol model is confirmed

Inspected the 111 MB patched module produced locally before the CI build:

```
magic:  \0 a s m 001 000 000 000        <- valid wasm header
node WebAssembly.Module:  VALID module, exports=92
b3d exports: ["b3d_bundle_slots_addr","b3d_lan_incoming","b3d_lan_camera_frame",
              "b3d_lan_camera_size","b3d_door_call","b3d_door_now"]
```

Two things this settles:

1. **The patched C++ compiles and links into a loadable module.** It is not a
   truncated or corrupt artefact; 92 exports resolve.
2. **`b3d_cloud_*` correctly does NOT appear in the export list.** Those functions
   are reached through `dlsym` on the stub handle, not exported to JS. Expecting
   them as exports would have been a wrong acceptance criterion — worth stating
   because the earlier acceptance script counted them as *strings*, which is the
   right check.

## What the local artefact cannot do

Its `bambustudio.js` has **0** occurrences of `B3DCloud`, because that link ran
before the `--pre-js` patch existed. The JS is generated at link time, so it cannot
be retrofitted onto an existing wasm — the pair must be produced together.

That is precisely what CI run `47698062110` does, with all four patches in place.

## So the gap is exactly one artefact pair

| Have | Need |
|---|---|
| valid patched wasm (29 cloud strings, 92 exports) | — |
| — | `bambustudio.js` that includes `B3DCloud` |
| all server-side pieces | — |
| proven mount-free delivery | — |

The CI build supplies the missing half in the same artefact pair.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done, ~7 MB PSS/session |
| CI -> Docker image | done |
| mount-free delivery | done |
| GUI drives the cloud path | waiting on run 47698062110 |

## Build timing

```
20:32:08  Overlay our wasm patches  success
20:32:08  Build                     running
20:37     still building (~5 min in, ~50 expected)
```

## Next
`switch-to-release.sh` on the Release: acceptance must print READY (4 checks) ->
boot on 8142 -> verify -> replace production.

## Blocked
Human sign-in; sign-in page sits behind Cloudflare (documented in docs/LOGIN.md).
