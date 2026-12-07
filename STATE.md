# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 23:00 CST

## MILESTONE 145: the docker build went green and still shipped the old file

The build passed, including the smoke test I spent three rounds fixing. Then:

```
docker run --rm --entrypoint sh ghcr.io/.../latest \
  -c "grep -n gzip /etc/nginx/sites-available/b3d"
15:    gzip off;
```

**`gzip off` in the image that was just built successfully.**

The cause is not the file or the Dockerfile:

```
repo      deploy/nginx-docker.conf:23   gzip on;             ✓ committed
Dockerfile:60   COPY deploy/nginx-docker.conf ...            ✓ correct path
image     layer created 2026-12-07T07:19:27+08:00
commits   4ac4e18 (gzip on)   08:18:18+08:00
          70f9b18 (wasm type) 08:20:55+08:00
```

**The layer predates both commits by about an hour.** It came from the build cache:

```yaml
cache-from: type=gha
cache-to:   type=gha,mode=max
```

GitHub Actions cache matched a `COPY deploy/nginx-docker.conf` layer from an earlier
build and reused it, even though the file content was different.

### Why this is the worst kind of failure

Every visible signal was green: build success, smoke test success, image pulled. The only
way to catch it was to open the image and read the file — which is the same lesson as
milestone 99 ("verify the artefact, not the pipeline"), now for the third time:

| round | pipeline said | artefact had |
|---|---|---|
| 99 | build success on sha ae3e725 | a binary from before that commit |
| 127 | ALL-PASS | a check that never ran |
| **145** | **build + smoke green** | **`gzip off` from an hour earlier** |

### What to do about it

The honest fix is not "add more cache busting" — it is to make the artefact state its own
provenance and to check it. Options:

1. **assert in the smoke test** that the config in the image matches the repo (compare a
   hash of `deploy/nginx-docker.conf` with the copied file) — catches this class exactly;
2. drop `cache-from` for the deploy layer only, which costs seconds, since `deploy/` is
   small and changes often;
3. embed a build-time stamp and print it at boot.

Option 1 is the one that keeps the cache and still refuses to ship a stale file. It is not
written yet — recorded here so the decision is not lost.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| CI -> Docker image | **green**, but ships a stale nginx config |
| gzip fix in the image | **no — build cache reused an old layer** |
| CI -> wasm bundle | run 47714180209 in progress (~90 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Add the config-hash assertion to the smoke test so a stale deploy file cannot ship.

## BLOCKED
A real ticket or a real account for sign-in.