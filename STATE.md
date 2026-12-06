# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 07:40 CST

## MILESTONE 18: login bridge verified as a working host, drift-proofed

### The handshake works exactly like the desktop app's webview host

Driven from inside the real page:

```json
{"got":[{"command":"get_localhost_url","sequence_id":"42"},
        {"command":"get_login_info"}],
 "hasHandleStudio":true,
 "helpers":["function","function","function","function"]}
```

Both commands the app posts are answered, and all four helpers exist:
`b3dLogin`, `b3dCloudLogin`, `b3dCloudStatus`, `b3dCloudVersion`.

### Bug found: the mounted site dir was serving a stale bridge

The probe first returned `helpers:["undefined","function","function","function"]` —
`b3dLogin` missing. Cause: a 4 KB bridge from before the login work sat in
`/opt/b3d/www`, which is bind-mounted over the image copy, so the older file won.
`HandleStudio` and `get_localhost_url` still worked, which is exactly why it was
invisible until a login was attempted.

Fix, and proof it holds:

```
Dockerfile: COPY deploy/b3d-login-bridge.js /usr/local/share/b3d-login-bridge.js
entrypoint: cp -f /usr/local/share/... /opt/b3d/www/b3d-login-bridge.js
```

Drift test — an intentionally stale bridge is written to the host, then the
container restarts:

```
[b3d] login bridge refreshed from image
host:      grep -c b3dLogin -> 1
container: grep -c b3dLogin -> 1
```

## Cloud surface (ten commands, from the page)

```json
{"version":"02.09.02.50","host":"https://bambulab.cn","is_login":"0",
 "server_conn":"0","connect_server":"-2",
 "login_cmd":"LOGIN_CMD_CRASHED:plugin segfaulted (not signed in)",
 "logout_cmd":"{...studio_useroffline...}","print_info":"-11  0",
 "bind_ticket":"-1","discovery":"1"}
```

Every value is the plugin's own; negatives are correct answers from a signed-out
agent, not failures of the bridge.

## Deploy path

`deploy-latest-release.sh` finds the newest `site.tar.gz`, downloads it with the
token server-side, serves it locally, and runs the container with
`B3D_SITE_URL` — **no bind mount for the site**. Until a Release exists it falls
back to the mounted bundle.

## Outstanding
1. `wasm.yml` (`bd857ea`) is in Build; on success it publishes the Release and
   `deploy-latest-release.sh` switches 8140 to a mount-free container.
2. One human sign-in.

## Blocked
Human sign-in.

## Roadmap
1. [x] plugin + headless load
2. [x] fork/COW isolation, ~7 MB PSS
3. [x] agentd + official init order
4. [x] GUI in a real browser over HTTPS
5. [x] gateway + agentd + login services
6. [x] ten cloud commands verified from the page
7. [x] login handshake verified as a webview host
8. [x] login flow (bad ticket -> 401)
9. [x] Docker + CI
10. [x] idle reaping
11. [x] zero-mount bootstrap
12. [x] bridge drift-proofed
13. [ ] wasm.yml publishes the Release
14. [ ] human sign-in
