# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 08:45 CST

## MILESTONE 149: production still works after every config change

Several rounds edited nginx, the entrypoint and the bridge, then reloaded production each
time. Re-verified all the paths that matter:

```
/cloud-login/status   200
/cloud-login/reset    200
/healthz              200
/                     200
```

and the websocket, end to end:

```
upgraded: True
event frame bytes: 89
half type: reply, payload 02.09.02.50
```

So the ticket callback is reachable and the plugin answers through it. Nothing regressed.

### A note on the measurement

A plain `curl` against `/cloud` hangs — a websocket upgrade holds the connection open by
design, so that is not a fault. The probe has to speak the protocol (send the upgrade, read
one frame, close). The earlier timeout in this round was my own tool choice, not a
service problem.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable, 163 MB first load |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| official closed plugin (server) | done; **re-verified after all edits** |
| multi-account isolation | measured |
| low memory | 52 MB idle |
| CI -> Docker image | green, hash asserted, gzip proven |
| deployment tooling | in sync, port free, disk fine |
| acceptance discriminates | proven with a negative and a positive bundle |
| CI -> wasm bundle | run started 00:34Z, ~8 min of ~90 |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run (~02:04Z expected).

## BLOCKED
A real ticket or a real account for sign-in. Route B is now documented as unverified for a
stated reason rather than recommended.