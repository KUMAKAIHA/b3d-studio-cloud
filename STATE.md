# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 03:15 CST

## MILESTONE 7: browser reaches the official plugin over wss

Probe executed **inside the page** (real Chrome 158, real TLS, real nginx), not in Node:

```
{"type":"gateway","event":"connected","session":"dd308c93-125c-4a25-927f-9196b3b58da0"}
{"type":"event","name":"ready","payload":"02.09.02.50"}
{"type":"reply","id":"1","status":"ok","payload":"02.09.02.50"}          <- plugin version
{"type":"reply","id":"2","status":"ok","payload":"0"}                   <- is_login
{"type":"reply","id":"3","status":"ok","payload":"https://bambulab.cn"} <- cloud host
{"type":"reply","id":"4","status":"ok","payload":"0"}                   <- server_connected
```

The path is now complete on the server side:

```
browser --wss--> nginx /cloud --http--> gateway:8200 --unix--> agentd child
                                                                  |
                                                    libbambu_networking.so
                                                                  |
                                                          api.bambulab.cn
```

## Live services on 211

| Unit | State |
|---|---|
| `b3d-agentd.service` | active — plugin host, socket `/run/b3d/agentd.sock` |
| `b3d-gateway.service` | active — ws gateway on `127.0.0.1:8200` |
| nginx `/cloud` | wss -> gateway, `proxy_read_timeout 3600s` |
| nginx `/bambu-api/` | same-origin proxy to `api.bambulab.cn` |
| site | `https://192.168.100.211:8100/` |

## Verified this round

| Claim | Evidence |
|---|---|
| Bambu API sends **no** CORS header | `curl -H 'Origin: ...'` -> `200`, no `access-control-allow-origin` |
| API proxy returns real JSON | `287 bytes`, `slicer/plugins/cloud 02.09.02.50` |
| Prefix proxy must use `^~` | plain prefix lost to the `\.(js|data)$` regex -> returned index.html |
| ws gateway replies correctly | 4/4 replies, correct values |
| in-page wss reaches the plugin | probe above |
| `wxwebview-sw.js` 404 fixed | now `200`, `application/javascript` |

## Still open

1. **wasm side does not use the bridge yet.** The page still runs the LAN-only stub;
   `can not find function bambu_network_connect_server` x ~20 per boot. The bridge
   exists and is proven, but the wasm build must call it. Requires a rebuild of
   `lan_printer_agent.cpp` against the gateway protocol — the build tree is intact
   at `/opt/b3dwork` (8926 objects), so this is an incremental relink.
2. `HandleStudio is not defined` — the wxWebView login page handler is missing,
   which is what the login UI posts to.
3. GitHub Actions docker image.

## Roadmap
1. [x] Official plugin located + downloaded
2. [x] Headless load + fork/COW per-user isolation (+2.6 MB each)
3. [x] agentd daemon, official init order, ticket chain
4. [x] GUI running in a real browser on 211 over HTTPS
5. [x] service-worker 404 fixed
6. [x] **browser -> wss -> gateway -> agentd -> official plugin, verified in-page**
7. [ ] wasm bridge actually used by the page (rebuild), real cloud login
8. [ ] GitHub Actions docker image
