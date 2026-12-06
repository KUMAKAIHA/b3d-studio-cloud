# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 02:4x CST

## Next Action
Build `agentd` HTTP/WS daemon: fork-per-session manager + JSON-RPC surface over the
real plugin. Then rebuild the wasm bridge so `bambu_network_*` calls forward over
WebSocket to the per-user child instead of hitting the LAN-only stub.

## Verified (evidence in agentd/*.cpp runs on 192.168.100.211)

| Fact | Evidence |
|---|---|
| Plugin zip downloads with no auth | `api.bambulab.com/v1/iot-service/api/slicer/resource?slicer/plugins/cloud=02.09.02.00` → url on public-cdn.bblmw.com |
| 5 .so files, x86-64, 64 MB total | `file` on extracted dir |
| `dlopen` headless OK | `dlopen_probe` → h non-null, 5/5 dlsym resolved |
| version 02.09.02.50 | `bambu_network_get_version()` |
| `create_agent` is a singleton | 3 calls → same pointer 0x…610 (distinct pairs 0/3) |
| fork+COW isolates per user | 3 children, each own agent ptr, own host, +2.6 MB RSS each |
| `build_login_cmd` segfaults pre-login | smoke_test rc=139 right after host print |

## Excluded
- One process serving many accounts: impossible, singleton proven.
- Separate account system: **not needed** — fork gives per-user isolation; identity = Bambu account.

## Blocked
none

## Flavor
阿里味（未锁定）

## Roadmap
1. [x] Locate & download official plugin
2. [x] Prove headless load + multi-instance strategy
3. [ ] agentd daemon (fork pool + WS JSON-RPC)
4. [ ] wasm bridge: forward `bambu_network_*` to agentd
5. [ ] GitHub Actions: wasm build + docker image
6. [ ] Deploy on 211, nginx TLS, verify real cloud login end-to-end
