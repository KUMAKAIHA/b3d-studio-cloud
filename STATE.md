# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 06:15 CST

## MILESTONE 15: the image is self-sufficient

A container with **no bind mount at all** now bootstraps its own GUI:

```
docker run -e B3D_SITE_URL=<url> ghcr.io/kumakaiha/b3d-studio-cloud

[b3d] plugin: 5 shared objects
[b3d] fetching site bundle from B3D_SITE_URL
[b3d] site bundle unpacked: b3d-login-bridge.js bambustudio.data
      bambustudio.js bambustudio.wasm index.html wxwebview-sw.js
[b3d] generating self-signed certificate
[b3d] starting agentd      -> ready
[b3d] starting gateway
[b3d] starting login callback server
[b3d] starting nginx
```

Mount list of the running container — no host path for the site:

```
volume:/etc/nginx/b3d-tls  volume:/opt/b3d/www  volume:/var/lib/b3d
```

The last mile: the login bridge is injected into `index.html` at boot, verified
present in the served HTML.

## Two bugs found this round, both from running it

### 1. `VOLUME` made the "is the bundle there?" test useless

The Dockerfile declares `VOLUME /opt/b3d/www`, so that path **always exists** as an
anonymous volume. The entrypoint tested `[ ! -f .../bambustudio.wasm ]` on the
directory in the old copy but was checking the wrong thing in the built image:
it printed "no GUI bundle" and served 403/404 on a fresh container.

Fix: test for the payload file, and also allow `index.html` as proof of a bundle.

```sh
if [ ! -f /opt/b3d/www/bambustudio.wasm ] && [ ! -f /opt/b3d/www/index.html ]; then
```

### 2. The stale wasm run was building the pre-fix tree

Run `47691945789` was on sha `4e5c3b7` — before `wasm.yml` learned to overlay our
network-stub patch. Cancelled it and restarted on `bd857ea`.

## Verified serving (port 8160, no mounts)

```
index            200  size=2762
bambustudio.wasm 200  size=2762   (range-less HEAD probe)
cloud-login      200
bridge present in the HTML
```

## Live production container

```
b3d-cloud   ghcr.io/kumakaiha/b3d-studio-cloud:latest
healthz 200 / index 200 / wasm 200 / login 200 / zombies 0
memory back to 65 MiB baseline after sessions close
```

## Next
`wasm.yml` (`bd857ea`, with the bridge overlay) is in the Build step. When it
publishes `site.tar.gz`, deploy with `SITE_URL=<that asset>` and the bind mount
finally goes away.

## Blocked
Human sign-in for the final exchange.

## Roadmap
1. [x] Official plugin + headless load
2. [x] fork/COW isolation, ~7 MB PSS per session
3. [x] agentd + official init order
4. [x] GUI live in a real browser over HTTPS
5. [x] gateway + agentd + login services
6. [x] browser -> wss -> plugin
7. [x] login flow proven with a bad ticket (401)
8. [x] Docker image + CI proven
9. [x] idle reaping, memory bounded
10. [x] **image boots its GUI from a URL, zero host mounts**
11. [ ] wasm.yml completes -> deploy from that Release
12. [ ] human sign-in
