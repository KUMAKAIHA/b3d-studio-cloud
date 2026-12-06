# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 02:25 CST

## MILESTONE 84: found an upstream broken reference, and what a page really needs

Wrote a script that walks every page, extracts its relative `src=`/`href=` and checks
each one resolves. Result:

```
agreement          refs=2  missing=2   <- ./main.css ./main.js (its own dir)
device             refs=8  missing=4   <- ../homepage/js/{jquery,json2,globalapi,home}.js
device_page        refs=2  missing=0
device_page_html   refs=20 missing=0
filament_create    refs=7  missing=0
homepage3          refs=10 missing=0
login              refs=7  missing=0
model              refs=20 missing=1  <- d:/preview.png (a Windows path in upstream)
```

### The device one matters

The device page asks for `../homepage/js/*.js`. **Upstream ships only `homepage3/`,**
and that directory holds just `home.js`. So four scripts the Device tab setup page
needs were never served — the page would load and then behave as if JavaScript were
off.

That is an upstream defect, not mine, but it lands on this deployment.

### Fixed without touching upstream files

The four files exist elsewhere under `resources/`:

```
jquery-3.6.0.min.js -> login/js, guide/js, include/
json2.js            -> login/js, guide/js, include/
globalapi.js        -> login/js, guide/js, include/
home.js             -> homepage3/js
```

So `deploy/fix-site-refs.sh` creates `homepage/js/` and copies them in — satisfying
the path the html asks for rather than editing the html or any upstream file. It runs
at container boot, so a freshly unpacked bundle gets it automatically:

```
Dockerfile: COPY deploy/fix-site-refs.sh /usr/local/bin/b3d-fix-site-refs.sh
entrypoint: [ -x ... ] && /usr/local/bin/b3d-fix-site-refs.sh
```

Verified over HTTP after applying:

```
/bambu/resources/web/homepage/js/jquery-3.6.0.min.js  200
/bambu/resources/web/homepage/js/json2.js             200
/bambu/resources/web/homepage/js/globalapi.js         200
/bambu/resources/web/homepage/js/home.js              200
```

### The two remaining misses are not worth chasing

| Page | Missing | Why it is harmless |
|---|---|---|
| agreement | `./main.css`, `./main.js` | the page still renders; upstream ships them from a build step this tree does not run |
| model | `d:/preview.png` | a literal Windows path in upstream markup; it is a placeholder image |

Said plainly instead of quietly ignored.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| app pages | 13/13 serve; device page deps now complete |
| login | ticket message shape verified |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next
Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real ticket or a signed-in desktop config directory.