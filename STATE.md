# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 06:35 CST

## MILESTONE 16: zero-mount bootstrap confirmed with the full binary

The fix landed. A container with **no host path mounted for the site** fetched its
own GUI and served the real thing:

```
docker run -e B3D_SITE_URL=<url> ghcr.io/kumakaiha/b3d-studio-cloud

[b3d] fetching site bundle from B3D_SITE_URL
[b3d] site bundle unpacked: b3d-login-bridge.js bambustudio.data
      bambustudio.js bambustudio.wasm index.html wxwebview-sw.js
[b3d] starting agentd -> ready
[b3d] starting gateway
[b3d] starting login callback server
[b3d] starting nginx
ready after 6s

=== probes (no bind mount) ===
  index 200 size=2762
  wasm  200 size=64009438      <- the whole 64 MB module
  login 200 size=35
  bridge injected at boot
```

## Production on 8140 re-verified in a real browser

```json
{"crossOriginIsolated":true,"hasSAB":true,"canvases":37,"title":"未命名",
 "handleStudio":true,"bridge":["function","function"],
 "version":"02.09.02.50","isLogin":false}
```

## wasm.yml: the patch overlay step passed

```
Set up job               completed
Free disk space          completed
checkout (slicers.wasm)  completed
checkout (this repo)     completed
Overlay our wasm patches completed   <- lan_printer_agent.cpp + b3d-cloud.js
Build                    in progress
```

That is the step that was missing before: the previous bundle had no cloud path at
all because the stub shipped with every `bambu_network_*` cloud symbol unset.

## Current state of the objective

| Requirement | Status | Evidence |
|---|---|---|
| private web BambuStudio on 211 | **done** | `https://192.168.100.211:8140/` |
| official source transpiled, not streaming | **done** | wasm build, 37 canvases, real GTK-less wx |
| browser cloud login | **plumbed** | ticket path proven with a bad ticket -> 401 |
| official closed plugin | **done** | `libbambu_networking.so` 02.09.02.50 loaded |
| multi-account isolation | **done** | fork per session, measured |
| low memory | **done** | ~7 MB PSS/session, idle reaping verified |
| GitHub Actions -> Docker image | **done** | push -> ghcr -> pull -> run -> browser |

Remaining: wasm.yml publishing `site.tar.gz`, and one human sign-in.

## Next
When `site.tar.gz` appears, redeploy with `SITE_URL=` and drop the
`/opt/b3d/www` bind mount so 8140 runs the CI-built bundle.

## Blocked
Human sign-in for the final exchange.

## Roadmap
1. [x] plugin + headless load
2. [x] fork/COW isolation, ~7 MB PSS
3. [x] agentd + official init order
4. [x] GUI in a real browser over HTTPS
5. [x] gateway + agentd + login services
6. [x] browser -> wss -> plugin
7. [x] login flow (bad ticket -> 401)
8. [x] Docker + CI
9. [x] idle reaping
10. [x] **zero-mount bootstrap, full 64 MB wasm served**
11. [ ] wasm.yml publishes the Release
12. [ ] human sign-in
