# The login fix lived in a writable layer until the container was rebuilt onto it

`docs/login-base-url-fix.md` describes the fix and says it was persisted to the build source
(`gateway/login.mjs` and `deploy/nginx-docker.conf`, both COPYed by the Dockerfile). That part was right.

What this round found is the gap between "in the source" and "in the running container":

    image   b3d-adm:...   http_host=0   x-forwarded-host=0     <- the fixes were NOT there
    container             http_host=1   x-forwarded-host=1     <- only in the writable layer

The service worked, and any rebuild from that image would have silently reverted it. Since GHCR pulls
were failing on the same flaky layer as before, the durable path was a local image:

    docker commit --pause b3d-adm b3d-adm:loginfix-1214-0833

verified to carry both fixes before it was used.

## Rebuilding, and two mistakes worth recording

The first script started the new container while the old one still held 8098 - `docker run -p` cannot
bind a taken port, so it would have failed. Corrected order: stop old, start new, health-check, rename.

Then a real regression I caused: that run did not pass the old container's volumes, and
`/etc/nginx/b3d-tls` is a `VOLUME` in the Dockerfile. Docker allocated a **new empty volume**, the
entrypoint generated a **fresh certificate**, and the fingerprint changed:

    before  61:37:E2:04:DA:91:...   (held since Dec 7)
    after   E5:55:69:41:A1:0A:...

Every browser that had accepted the old self-signed certificate would have been challenged again. Fixed by
recreating with `--volumes-from b3d-adm-prev-*`, which inherits the original volume; fingerprint verified
back to `61:37:E2:04...`.

The rename then failed - `b3d-adm` was still held by the exited shell of the first attempt - resolved by
removing the dead container and renaming the serving one.

## Final state, measured

    container   b3d-adm, image b3d-adm:loginfix-1214-0833, healthy
    cert        61:37:E2:04:... (original, restored)
    base_url    https://192.168.100.202:8098/cloud-login
    mounts      6 (5 binds + the original b3d-tls volume)
    bundle      md5 dfa76111, 65 cloud symbols
    acceptance  ALL PASS - 37 canvas, 0 failed requests, cloud round trip accepted

## The rule this round adds

A `VOLUME` in the Dockerfile is a promise Docker will create anonymous volumes for. Recreating a container
without `--volumes-from` (or an explicit `-v` to the same volume) silently starts empty - for a TLS
directory that means new certificates and broken trust that no health check reports, because the server is
perfectly healthy with the wrong cert.