# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 18:20 CST

## MILESTONE 58: the switch was rehearsed, not assumed

Brought up a candidate on :8146 from the published bundle URL, ran the same checks
the real switch runs, then removed it. **Production was never touched.**

```
production before      8140 healthz=200
bundle reachable       current.tar.gz 200 261833437

candidate               up after 10s, booted from the bundle URL
mounts                 bind:/var/lib/b3d  bind:/etc/nginx/b3d-tls  volume:/opt/b3d/www
  /                     200  2762
  /bambustudio.wasm     200  64009438
  /favicon.ico          200  98006
  /cloud-login/status   200  35
  /bambu/resources/web/homepage3/home.html          200  34169
  /bambu/resources/web/device_page/dist/index.html  200   1383
  /nothing-xyz          404   <- not masked

cleanup                removed
production after       8140 healthz=200
```

### Why this matters more than the checks themselves

`volume:/opt/b3d/www` in the mount list is the proof: the candidate has **no host
site directory**, it fetched everything from the bundle URL and still serves all 13
app pages. That is the "mount-free delivery" requirement demonstrated end to end,
with production standing untouched throughout.

The rehearsal deliberately ran on a *stock* bundle, so it proves the **mechanics**
of the switch and knows the cloud checks will fail until the patched bundle lands.
Separating these two questions is why the rehearsal is useful now instead of later.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | **done and rehearsed** |
| login | documented, 3 paths |
| **GUI drives the cloud path** | run 47701277429, ~14 min in |

## Next
On Release: `TAR=<asset> bash /opt/switch-to-release.sh` — its candidate phase is
already proven, so a failure there would mean the bundle, not the machinery.

## Blocked
Human sign-in.
