# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 05:00 CST

## MILESTONE 12: the real Bambu login flow is wired

The desktop app logs in like this (`WebUserLoginDialog.cpp` + `HttpServer.cpp`):

```
open <host>/sign-in in a webview
Bambu's page asks:  {command:"get_localhost_url"}
app answers:        {response:{base_url:"http://127.0.0.1:13618"}}
user signs in -> Bambu redirects  http://127.0.0.1:13618/callback?ticket=..&redirect_url=..
app exchanges the ticket and calls change_user()
```

That is now implemented server-side instead of in a desktop webview:

```
gateway/login.mjs      callback server on 127.0.0.1:13618
                       /get_localhost_url  -> {"response":{"base_url":...}}
                       /callback?ticket=   -> agentd ticket_login -> plugin
                       /status             -> {phase, detail}
nginx /cloud-login/    same-origin proxy to it
b3d-login-bridge.js    window.b3dLogin() opens the real sign-in popup and
                       polls /status until the server finishes the exchange
```

## Verified with a deliberately invalid ticket

```
GET /cloud-login/get_localhost_url
  -> {"response":{"base_url":"http://127.0.0.1:13618"}}

GET /cloud-login/callback?ticket=not-a-real-ticket
  -> HTTP 401

GET /cloud-login/status
  -> {"phase":"failed","detail":"ticket rejected","at":1796585595385}
```

That is the whole chain exercised: nginx -> login.mjs -> gateway -> agentd ->
the real `libbambu_networking.so` rejecting a bad ticket. Only a genuine ticket
from a human sign-in is missing, and that needs a person at a browser.

## Live state

| Item | Value |
|---|---|
| container | `b3d-cloud` from `ghcr.io/kumakaiha/b3d-studio-cloud:latest`, healthy |
| GUI | `https://192.168.100.211:8140/` |
| login callback | `https://192.168.100.211:8140/cloud-login/` |
| docker.yml | **conclusion: success** |
| wasm.yml | in progress (full build, ~53 min) |

## Next
1. wasm.yml publishes `site.tar.gz` -> point the container at that Release and
   drop the `/opt/b3d/www` mount.
2. A human runs `b3dLogin()` once with a real account to confirm the exchange.

## Blocked
Real-account sign-in needs a person; everything up to the ticket is proven.

## Roadmap
1. [x] Official plugin + headless load
2. [x] fork/COW per-user isolation
3. [x] agentd + official init order
4. [x] GUI live in a real browser over HTTPS
5. [x] gateway + agentd services
6. [x] browser -> wss -> plugin
7. [x] login bridge injected
8. [x] Docker image built and verified
9. [x] CI proven: push -> ghcr -> pull -> run -> browser
10. [x] **real login flow wired end to end (ticket path proven with a bad ticket)**
11. [ ] wasm.yml publishes the bundle
12. [ ] human sign-in confirms the exchange
