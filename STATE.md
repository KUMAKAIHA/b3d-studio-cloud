# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 04:00 CST

## MILESTONE 10: Docker image builds and runs

Image built from source on 211, 15/15 layers, then run and verified.

```
=== container ===
b3d-cloud | Up | 0.0.0.0:8140->8100/tcp, 0.0.0.0:8141->8101/tcp

=== probes from outside ===
  healthz     200
  index       200 2762
  wasm        200 64009438
  bridge      200
  http redir  301

=== inside ===
  plugins: 5
  agentd socket ok
  gateway 200
```

Real browser against the container (port 8140):

```json
{"crossOriginIsolated":true,"hasSAB":true,"canvases":37,"title":"未命名",
 "handleStudio":true,"bridge":["function","function"],"version":"02.09.02.50","isLogin":false}
```

Every layer works: isolation, GUI, login bridge, and the official plugin
(version 02.09.02.50) reached from inside the page.

## Two deployments now live on 211

| Port | How | Notes |
|---|---|---|
| 8100 | bare metal (nginx + systemd) | first deployment, still up |
| 8140 | Docker container b3d-cloud | --restart unless-stopped, GUI mounted from /opt/b3d/www |
| 8141 | container http->https redirect | 301 verified |

## What the image contains

| Part | Detail |
|---|---|
| base | debian:12-slim |
| agentd | compiled from agentd/ + vendored headers, /usr/local/bin/b3d-agentd |
| gateway | gateway/gateway.mjs, no npm dependencies |
| plugin | 5 .so from public-cdn.bblmw.com, 22 MB networking lib |
| certs | official slicer_base64.cer + printer.cer |
| nginx | TLS, COOP/COEP/CORP, /cloud ws, /bambu-api proxy |
| entrypoint | generates a cert if none mounted, starts all three, exits if any dies |

## CI added

| Workflow | Trigger | Does |
|---|---|---|
| wasm.yml | manual + weekly cron | full build.sh bambu, publishes site.tar.gz Release |
| docker.yml | push to Dockerfile/agentd/gateway | pulls that asset, builds, pushes ghcr.io, smoke-tests |

Splitting them is deliberate: the 53-minute wasm build runs once per upstream
release, while the image rebuilds in ~2 minutes on every code change.

## Next Action
1. Make wasm.yml actually run once end-to-end (it is the only unverified piece).
2. Point the container at that Release instead of the mounted /opt/b3d/www.
3. Real Bambu ticket login through b3dCloudLogin().

## Blocked
none.

## Roadmap
1. [x] Official plugin located + downloaded
2. [x] Headless load + fork/COW isolation
3. [x] agentd daemon + official init order
4. [x] GUI live in a real browser on 211 over HTTPS
5. [x] gateway + agentd services
6. [x] browser -> wss -> plugin verified in-page
7. [x] login bridge injected (no rebuild)
8. [x] Docker image built, run, and verified end to end
9. [ ] CI wasm workflow proven once
10. [ ] real ticket login
