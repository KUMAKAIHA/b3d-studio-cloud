# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 09:15 CST

## MILESTONE 156: fetch mode serves the pages the app actually requests

The last unanswered risk in the switch: after the container fetches its bundle instead of
reading a host mount, do the wxWebView pages still resolve? Those pages are fetched over HTTP
(116 requests on a single project open, measured last round), and nginx serves them from
`root /opt/b3d/www`.

Rehearsed on port 8196 with a container started exactly as `switch-to-release.sh` will:

```
up after 10s

/bambu/resources/web/homepage3/home.html        200
/bambu/resources/web/homepage3/left.html        200
/bambu/resources/web/homepage3/css/common.css   200
/resources/web/device_page/dist/index.html      200

unpacked into /opt/b3d/www
resources/web: 17 entries
```

So the two modes converge on the same path — one populates it from a mount, the other from the
tarball — and nginx does not care which. The pages resolve either way.

## What is now covered before the bundle arrives

| Risk | Evidence it is not a problem |
|---|---|
| bundle unreachable from the container | fetched 261,833,437 bytes via the bridge gateway |
| unpack fails | 11 files appeared in `/opt/b3d/www` |
| nginx cannot serve the app | `/` and `/bambustudio.wasm` 200 |
| **wxWebView pages 404** | **4 real page paths 200, resources/web has 17 entries** |
| candidate cannot start | healthz 200 in 10 s |

The switch script checks eight paths before promoting; this rehearsal covered the ones it does
not reach — the wxWebView tree it only samples with two.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible, portable |
| official closed plugin (server) | done, re-verified |
| multi-account isolation | mechanism measured; two signed-in sessions not observed |
| low memory over 1.5 h | 1 process, 52 MB, unchanged |
| first-load payload | 163 MB, cached 30 days immutable |
| **fetch-mode pages** | **verified: 4 paths 200, 17 entries in resources/web** |
| CI -> Docker image | green, hash asserted, gzip proven |
| CI -> wasm bundle | run started 00:34Z, ~22 min of ~90 |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the wasm run (~02:04Z).

## BLOCKED
A real ticket or a real account for sign-in.