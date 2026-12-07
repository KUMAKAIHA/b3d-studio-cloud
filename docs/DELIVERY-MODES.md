# Two ways the GUI reaches the container, and which one production uses

Both work. They are not interchangeable in operation, and confusing them would make a
deploy look broken.

## A. Mounted site directory (what production runs today)

```
docker run ... -v /opt/b3d/www:/opt/b3d/www ...
```

* 706 MB on disk, already unpacked;
* the container serves whatever is in that directory;
* **no fetch at boot** — `B3D_SITE_URL` is not set;
* changing the GUI means changing files in the mount.

## B. Fetched bundle (what `switch-to-release.sh` starts)

```
docker run ... -e B3D_SITE_URL="http://192.168.100.211:8903/current.tar.gz" ...
```

* a 249 MB tarball served by the `b3d-bundles` container on :8903;
* the entrypoint downloads and unpacks it into `/opt/b3d/www` at boot;
* changing the GUI means replacing that tarball and recreating the container.

## Measured state right now

```
production container   B3D_SITE_URL: not set      -> path A
/opt/b3d/www           706 MB
b3d-bundles            Up 2 hours, :8903 -> 80
current.tar.gz         261,833,437 bytes, HTTP 200
```

**So the bundle server is running and serving a bundle, while production does not use it.**
The tarball is a leftover from an earlier path-B deploy; the container was later started
with the mount instead.

## What this means for the next deploy

`switch-to-release.sh` will start the candidate with path B. After the swap, production will
*fetch at boot* rather than *read a mount*. That is a real change of mechanism during the
same operation, and it is worth knowing before watching the outcome:

| Before | After |
|---|---|
| GUI from `/opt/b3d/www` (host mount) | GUI fetched from `:8903` into the container |
| updating the GUI = replace files | updating the GUI = replace the tarball, recreate |
| a host file change is live | a host file change does nothing |

Both are supported by the entrypoint (it tests for a payload, then falls back to
`B3D_SITE_URL`). The switch is not a regression; it is a different mode, and the direction
of travel is towards B because that is what "no bind mounts" was for.

## One thing to check after the swap

The candidate is verified on eight paths before promotion, so a broken fetch would be
caught there. What is not currently checked is *which mode* won — the log line
`[b3d] fetching site bundle from ...` versus an outright mount. Worth reading after the
swap to confirm the container is in the mode expected, rather than assuming.