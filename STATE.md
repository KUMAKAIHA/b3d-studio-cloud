# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 17:50 CST

## MILESTONE 56: the switch script would have broken production

Checked it before using it, and found three real problems:

| # | Problem | Consequence |
|---|---|---|
| 1 | `TAR=/opt/b3d/site-cache/site.tar.gz` | I deleted that directory last round — the switch would abort or, worse, use a wrong path |
| 2 | only `/healthz` + `.wasm` were checked | a bundle missing `resources/` passes, then every app page 404s in production |
| 3 | `docker rm -f b3d-cloud` **before** starting the replacement | if the new container fails to start, the site is simply gone |

### Rewritten with the ordering fixed

```
1. acceptance on the bundle            (refuse unless READY)
2. serve it on :8903
3. candidate on :$CAND with production still serving
4. candidate must serve app + pages + favicon, and 404 unknown paths
5. only now: park the old container, promote the candidate, then delete the parked one
6. verify on the final port
```

Every step has `fail()` which prints "production untouched" and exits — so a bad
bundle costs a message, not an outage.

### Acceptance extended

Checks 5 and 6 added: `resources/web` present with ≥10 pages, `homepage3` and
`device_page` present, `favicon.ico` present.

Run against the current rollback bundle:

```
CHECK 1-3 (cloud symbols)   FAIL   <- correct, it is a stock bundle
CHECK 4 (lan entry)         PASS
CHECK 5 resources/web: 16 pages
        homepage3/home.html          PASS
        device_page/dist/index.html  PASS
CHECK 6 favicon.ico                  PASS

RESULT: NOT READY (3 failed, 1 passed)
real_rc=2
```

That is exactly the discrimination needed: it separates "has the pages but not the
cloud" from "has neither", and it returns non-zero so it can gate an automated
switch.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done, now with a safe switch |
| login | documented, 3 paths |
| **GUI drives the cloud path** | run 47701277429, ~12 min in |

## Next
On READY: `bash /opt/switch-to-release.sh` with `TAR` pointing at the new asset.

## Blocked
Human sign-in.
