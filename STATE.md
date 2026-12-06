# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 08:20 CST

## CRITICAL FINDING: the GUI does not use the cloud bridge yet

Clicking into the Device tab and the account area produced this in the console:

```
[b3d] login bridge ready -> wss://192.168.100.211:8140/cloud
[b3d] cloud connected
[NetworkAgent.cpp:655] can not find function bambu_network_connect_server
[NetworkAgent.cpp:655] can not find function bambu_network_refresh_connection
[NetworkAgent.cpp:655] can not find function bambu_network_start_subscribe
... 20 more, including change_user, build_login_cmd, bind, ping_bind
```

The bridge is connected, but **the wasm module never calls it**, because the
deployed `bambustudio.wasm` is the stock LAN-only stub:

```
local  wasm-bridge/lan_printer_agent.cpp : b3d_cloud_connect_server  x2, registered x1
deployed bambustudio.wasm string search    : b3d_cloud  x0
```

So "ten cloud commands verified from the page" was true but incomplete: those
went over the **websocket protocol directly**, not through the app's own
`NetworkAgent` vtable. The GUI's cloud calls still hit the empty stub table.

## What this changes

Nothing about the server side — agentd, the plugin, the login flow and the
gateway all work. What is missing is the **rebuilt wasm with the overlay**, which
is exactly what `wasm.yml` produces. Until that bundle is deployed:

- the app's own Device/login UI cannot reach the cloud
- only protocol-level calls (what I drove manually) do

## The relink saga, restated honestly

Earlier attempts to patch the stub and relink locally failed on sysroot port
regeneration (`libpng` without atomics; `emscripten_longjmp`; `emar` append
semantics). Those were real obstacles, not excuses — but the conclusion stands:
**the bundle must be produced by a clean full build**, which is why `wasm.yml`
exists and why it overlays `wasm-bridge/` before building.

## Outstanding
1. `wasm.yml` (28+ min in, ~50 min expected) -> publishes `site.tar.gz`.
2. Deploy that Release; the GUI then really drives the cloud path.
3. One human sign-in.

## Blocked
Nothing external. The build is running; sign-in needs a person.

## Roadmap
1. [x] plugin + headless load
2. [x] fork/COW isolation
3. [x] agentd + official init order
4. [x] GUI in a real browser over HTTPS
5. [x] gateway + agentd + login services
6. [x] ten cloud commands (protocol level)
7. [x] login handshake as a webview host
8. [x] login flow (bad ticket -> 401)
9. [x] Docker + CI
10. [x] idle reaping
11. [x] zero-mount bootstrap
12. [x] bridge drift-proofed
13. [x] container isolation + restart resilience
14. [ ] **wasm with cloud overlay -> GUI drives the cloud path**
15. [ ] human sign-in
