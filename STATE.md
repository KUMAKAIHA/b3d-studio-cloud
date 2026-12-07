# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 22:50 CST

## MILESTONE 144: two pipelines were broken and I had only been watching one

### The docker builds had been failing for five pushes

```
d2b6d4f  failure   (fixed in this round)
70f9b18  failure
4ac4e18  failure
782b932  failure
930a97f  failure
```

I had been checking `wasm.yml` every round and not `docker.yml`. The consequence:

```
docker run --entrypoint sh ghcr.io/.../latest -c 'grep -c "gzip on" ...'  ->  0
```

**`:latest` does not contain the gzip fix.** The 163 MB measured last round came from me
copying the config into the running container by hand; the image still serves 432 MB and
would revert to that on any recreate.

### The cause was my own guard

Milestone 120 added to `deploy/entrypoint.sh`:

```sh
if [ ! -f /opt/b3d/www/bambustudio.wasm ] && [ ! -f /opt/b3d/www/index.html ]; then
  echo "FATAL: site directory has no payload; refusing to serve an empty app"
  exit 1
fi
```

and the CI smoke test ran a container **with no site bundle** — exactly the case the guard
refuses. `docker run` was followed by a curl loop that could never connect: `exit code 7`.

**Both behaviours were correct. They just disagreed.**

### The fix gives the test a real bundle rather than weakening the guard

```sh
mkdir -p /tmp/site
printf "<!doctype html>..." > /tmp/site/index.html
head -c 1024 /dev/urandom > /tmp/site/bambustudio.wasm
tar -czf /tmp/site.tar.gz -C /tmp/site .
python3 -m http.server 8977 &
docker run ... -e B3D_SITE_URL=http://127.0.0.1:8977/site.tar.gz ...
```

This exercises the container's own fetch-at-boot path, so the smoke test now covers more
than it did before, and the guard keeps protecting production.

### Also found: the site tree carries resources twice

```
/opt/b3d/www/bambustudio.data   370M    <- preloaded into MEMFS at build time
/opt/b3d/www/resources          274M    <- the same tree, also on disk
/opt/b3d/www                    706M total
```

Access logs show **zero** HTTP requests for `resources/web`: the app reads them from MEMFS.
So the 274 MB on disk is redundant for normal operation.

**Not removed yet.** Both `/resources/...` and `/bambu/resources/...` answer 200, and the
alias in the entrypoint was added for a reason that was measured at the time (page 404s).
Whether the disk copy is load-bearing for some path not exercised yet is not established,
and 274 MB is not worth breaking a page over without evidence.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| **CI -> Docker image** | **was failing 5x; smoke test fixed, rebuilding** |
| gzip fix in the image | **no** — currently hand-applied to the running container only |
| CI -> wasm bundle | run 47714180209 in progress (~81 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Confirm the docker build passes and that `:latest` contains `gzip on`.

## BLOCKED
A real ticket or a real account for sign-in.