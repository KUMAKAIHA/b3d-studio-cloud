# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 02:5x CST

## Next Action
Rebuild the wasm bridge: replace the LAN-only stub's cloud symbols with
WebSocket forwarding to agentd (via the existing `lan-printer-link.js` path), then
recompile `bambu-studio` and redeploy. The build tree survives at `/opt/b3dwork`
on 202, so this is an incremental relink, not a 53-minute cold build.

## Verified on 192.168.100.211 (live runs)

| Fact | Evidence |
|---|---|
| Plugin zip downloads unauthenticated | `api.bambulab.com/v1/iot-service/api/slicer/resource?slicer/plugins/cloud=02.09.02.00` → CDN url |
| 5 .so files, x86-64, 64 MB | `file` on extracted dir |
| `dlopen` headless OK | `dlopen_probe`: h non-null, 5/5 dlsym resolved |
| version = 02.09.02.50 | `agentctl version` |
| `create_agent` is a process singleton | 3 calls → identical pointer, distinct pairs 0/3 |
| fork+COW isolates users | 3 children, own agent ptr, own host; **+2.6 MB RSS each** |
| `build_login_cmd` segfaults pre-login | `agentctl login_cmd` → `err LOGIN_CMD_CRASHED`, daemon survives |
| `build_logout_cmd` emits official JSON | `{"command":"studio_useroffline","sequence_id":"10001"}` |
| agentd serves many sessions | unix socket + fork per connection, live test passes |

## Excluded
- One process serving many accounts: impossible, singleton proven.
- Separate account system: **not needed** — fork gives per-user isolation; identity = the user's own Bambu account.
- Threads instead of fork: `create_agent` returns process globals, so threads share an account.

## Blocked
none

## Flavor
阿里味（未锁定）

## Roadmap
1. [x] Locate & download official plugin
2. [x] Prove headless load + multi-instance strategy
3. [x] agentd daemon (fork pool + line protocol) — **live, tested**
4. [ ] wasm bridge: forward cloud `bambu_network_*` to agentd
5. [ ] GitHub Actions: wasm build + docker image
6. [ ] Deploy on 211, nginx TLS, real cloud login verified end-to-end
