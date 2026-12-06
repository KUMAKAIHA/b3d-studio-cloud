# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 14:45 CST

## MILESTONES 42–44: resources missing, and nginx lying about it

### 42. The bundle had no resources/

nginx's log showed a real client asking for pages that 404'd:

```
open() "/opt/b3d/www/bambu/resources/web/homepage3/bambustudio.js" failed (2: No such file)
client: 192.168.100.203
```

Cause: the CI packaging step copied only `html/js/wasm/data` — **274 MB of
`resources/` was never included**, so every wxWebView frame that opens one of
Bambu's own pages (homepage, device, login, model) got nothing.

Fixed in `wasm.yml`: copy `$RUNNER_TEMP/w/bgui/resources` into the bundle and report
its size and page count.

### 43. 211 was 404ing live, so it was patched immediately

Waiting ~50 minutes for a new bundle was not acceptable for a site already in use.
Moved the resources over the network:

`202 packs 95 MB tar -> docker nginx:alpine publishes it on :8908 -> 211 pulls`

```
274M  resources
16    web pages
resources/web/homepage3/home.html   34169 bytes
resources/web/login/js/login.js     3976 bytes
```

Two failed attempts before this are worth recording: an http.server started over
ssh died with the session, and a local scp relay lost the file to a path mismatch.
The docker container survived and served 95 MB reliably.

The app requests `bambu/resources/...` while the files sit at `resources/...`, so a
`bambu/resources -> ../resources` symlink was added to match what the app asks for.

### 44. nginx was answering 200 for files that do not exist

```
/no-such-file-xyz  ->  200, 2762 bytes   (index.html)
```

That makes every missing resource look like success. My first fix was wrong:

```nginx
try_files $uri $uri/ /index.html =404;   # =404 is not a fallback after a URI
```

`=404` must be a **standalone** fallback; treated as trailing text it is ignored and
`index.html` still wins — which is why the fake 200 survived one rebuild. Correct:

```nginx
try_files $uri $uri/ =404;
```

This app is not an SPA router; every route it needs is a real file.

Verified after the second rebuild:

```
/bambu/resources/web/homepage3/home.html  200  34169
/bambu/resources/web/login/js/login.js    200   3976
/nothing-xyz                              404    153     <- no longer the app shell
/                                         200
/bambustudio.wasm                         200
/cloud-login/status                       200
/healthz                                  200
```

## Defect count: 14

build plumbing 5 · wasm/page integration 5 · server runtime 2 · static serving 2

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done, pages now served |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done, resources now bundled |
| mount-free delivery | done |
| login transport + state | done |
| GUI drives the cloud path | waiting on the wasm bundle |

## Next
New bundle (with resources) -> `switch-to-release.sh` -> UI probe.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
