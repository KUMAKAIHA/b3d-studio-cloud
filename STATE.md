# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 07:40 CST

## MILESTONE 97: full recovery drill, and a cold-start effect distinguished from a fault

### Why not a real reboot

This host runs **twelve production containers** — printfarm, pf-bambu-slicer, spoolman,
nodered, astrbot, napcat, qinglong and others. Rebooting to test my two would have
interrupted all of them. So the drill stopped only this project:

```
docker stop b3d-cloud b3d-bundles
docker start b3d-bundles  ;  docker start b3d-cloud
  healthy after 2s
```

### The whole chain came back

```
/                                                    200
/favicon.ico                                         200
/bambustudio.wasm                                    200
/cloud-login/status                                  200
/healthz                                             200
/bambu/resources/web/homepage3/home.html             200
/bambu/resources/web/homepage/js/jquery-3.6.0.min.js 200
/testmodel/cube20.stl                                200
```

and the boot log shows the self-healing steps running on a cold start:

```
[b3d] login bridge refreshed from image
[b3d] page refs: filled 4 file(s) into homepage/js
[b3d] resources: 17 web pages
[b3d] agentd ready -> gateway -> login -> nginx
```

### The false alarm, and the fix for it

The first cloud call after restart returned `""`. That looks like breakage. Three
follow-up attempts failed for a silly reason — my inline Node had its `\t` turned into a
literal tab by an escaping layer, so the probe never ran. With that fixed:

```
version  -> "02.09.02.50"
host     -> "https://bambulab.cn"
is_login -> "0"
```

So the empty answer was a **cold-start effect**: the first connection arrives while the
freshly-forked child is still initialising the plugin, and that first request times out.
Not a fault, and worth knowing because the first page load after a restart behaves
differently from every later one.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done; recovers in 2 s |
| official source transpiled | done |
| official closed plugin (server) | done, answers correctly after restart |
| multi-account isolation | done, deployed |
| low memory | done; 8 concurrent users ~12 MB, settles back |
| CI -> Docker image | done, self-pruning deploys |
| mount-free delivery | done, rehearsed |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step; ticket message verified |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
Wasm Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## BLOCKED
Real account sign-in, and one human file-pick to exercise slicing.