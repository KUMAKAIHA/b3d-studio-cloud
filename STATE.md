# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 23:45 CST

## MILESTONE 77: the isolation fix is in production

Image `47705380313` (sha 0e94cc5) was built, pulled and deployed to 8140:

```
docker exec b3d-cloud strings /usr/local/bin/b3d-agentd | grep -c "refusing to reuse"
-> 1

/                      200
/favicon.ico           200
/cloud-login/status    200
/healthz               200
```

That string is the bail-out branch of the slot allocator, so its presence means the
rewritten allocation loop is the one compiled into the running binary.

## Two artefacts, both current

| Artefact | Run | sha | State |
|---|---|---|---|
| docker image | 47705380313 | 0e94cc5 | built, deployed, verified |
| wasm bundle | 47704074837 | df2811b | Build step in progress |

`check-build-sync.sh` reports both in sync relative to their own inputs — the commits
since each sha touch only documentation and other-pipeline paths.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done: fixed, verified live, now deployed |
| low memory | done: 66 MiB idle, no leak after 12 connections |
| CI -> Docker image | done: auto-built on push, pulled and run |
| mount-free delivery | done, rehearsed on a spare port |
| login | seed works; path A needs a real desktop session |
| **GUI drives the cloud path** | the one open item, waiting on the bundle |

## Why the last item is the only one left

The deployed bundle is the stock stub: `b3d_cloud` strings = 0, so the app own
NetworkAgent cannot resolve the cloud functions and no in-app cloud call can work.
Everything behind it is measured — plugin answers, isolation, memory, delivery.
The bundle under construction is what closes the gap.

## Next
Bundle Release -> `TAR=<asset> bash /opt/switch-to-release.sh` -> `accept-b3dcloud.sh`
must print READY.

## Blocked
A signed-in desktop config directory (path A) or a real ticket (path C).