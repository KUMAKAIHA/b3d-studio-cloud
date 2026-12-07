# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 21:30 CST

## MILESTONE 140: the swap path is safe, and the candidate port does not collide

Read `switch-to-release.sh` before needing it, because the wrong assumption here would
mean downtime at the worst moment.

### What it actually does

```
1. acceptance on the tarball        (4 files + b3d_cloud symbols + bridge)
2. publish to the bundle server     (so the container can fetch it)
3. candidate on :$CAND              (production still serving)
4. candidate must serve 8 paths     (app, wasm, js, bridge, favicon, 2 pages)
   AND a missing path must 404      (not the app shell)
5. rename b3d-cloud -> b3d-old
   rename b3d-next -> b3d-cloud     (old container removed only after the new one passed)
```

Two properties worth naming:

| Property | Evidence |
|---|---|
| production is never down during the attempt | the candidate runs on another port first |
| a failure leaves production untouched | `fail()` exits before step 5, and the rename is two steps with rollback |

### The port question

`8141` is already in use — it is the current container's second mapping (`8101 -> 8141`).
That looked like a blocker until the default was read:

```sh
CAND=$((PORT+2))     # PORT=8140 -> candidate on 8142
SRV=8903             # bundle server, not currently running
```

So the candidate uses **8142**, no collision, and `bundle-server.sh start` will bring 8903
up for the fetch.

## The order to run when the bundle lands

```
tar xzf site.tar.gz          # or download the release asset
bash switch-to-release.sh    # acceptance -> publish -> candidate -> 8 paths -> swap
node deploy/assert-stub-coverage.mjs    # expect 16 -> 0
node deploy/e2e-ui.mjs                  # expect the sliced plate again
```

The last two are the ones that answer the objective; the first two only get it deployed.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| acceptance baseline | 16 owned symbols missing; target 0 |
| **swap path reviewed** | **safe: candidate first, 8 paths, atomic rename** |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| CI -> wasm bundle | run 47714180209 in progress (~69 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait. When the release exists: download, switch, then run the two assertions.

## BLOCKED
A real ticket or a real account for sign-in.