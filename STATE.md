# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 02:40 CST

## Next Action
1. Get a REAL ticket and prove `ticket_login` end-to-end. Real tickets arrive at
   `https://bambulab.cn/...?ticket=<T>` (or via the studio login page at
   `resources/web/login`). Feed one to `agentctl <sock> ticket_login <ticket>`.
2. Investigate `connect_server` returning **-2 (ConnectFailed)** — that is the actual
   blocker behind `get_my_token rc=-1 http=0`: the plugin's HTTP/MQTT stack never
   comes up. Hypothesis: `set_queue_on_main_fn` is wired to run inline, but the
   plugin expects a real main loop to pump its network thread.

## Verified on 192.168.100.211 (live runs)

| Fact | Evidence |
|---|---|
| Plugin zip downloads unauthenticated | `api.bambulab.com/v1/iot-service/api/slicer/resource?slicer/plugins/cloud=02.09.02.00` → CDN |
| 5 .so files, x86-64, 64 MB | `file` on extracted dir |
| `dlopen` headless OK | `dlopen_probe`: 5/5 dlsym resolved |
| version = 02.09.02.50 | `agentctl version` |
| `create_agent` is a process singleton | 3 calls → identical pointer; distinct pairs 0/3 |
| fork+COW isolates users | own agent ptr, own host; **+2.6 MB RSS each** |
| `build_login_cmd` segfaults pre-login | `err LOGIN_CMD_CRASHED`, daemon survives |
| `build_logout_cmd` emits official JSON | `{"command":"studio_useroffline","sequence_id":"10001"}` |
| agentd serves many sessions | unix socket + fork per connection, live test passes |
| `set_cert_file` accepted | `-> 0` with `/opt/b3d/plugin/resources/cert` |
| `set_extra_http_header` accepted | `-> 0`, generated slicer UUID logged |

## Init order that matches GUI_App::on_init_network()
```
set_config_dir -> init_log -> set_cert_file -> callbacks
                -> set_country_code -> set_extra_http_header -> start
```
Missing `set_cert_file` or `set_extra_http_header` must not be assumed harmless: both
are in the official sequence and both are now wired.

## Open problem
`connect_server` → **-2**. `get_my_token` → **-1, http=0** (no HTTP request emitted).
Both point at the plugin's network stack not being pumped. Next probe: replace the
inline `set_queue_on_main_fn` with a real single-threaded event loop thread, and give
`init_log`/`start` a settled window before the first cloud call.

## Excluded
- One process serving many accounts: impossible, singleton proven.
- Missing certs as the ticket failure cause: certs now loaded, failure unchanged.
- Missing HTTP headers as the cause: headers now sent, failure unchanged.

## Blocked
none (no user input needed yet)

## Roadmap
1. [x] Locate & download official plugin
2. [x] Prove headless load + multi-instance strategy
3. [x] agentd daemon (fork pool + line protocol) — live, tested
4. [x] Official init sequence incl. cert + HTTP headers
5. [~] Ticket login: plumbing in place, blocked on plugin network stack
6. [ ] wasm bridge: forward cloud `bambu_network_*` to agentd
7. [ ] GitHub Actions: wasm build + docker image
8. [ ] Deploy on 211, nginx TLS, real cloud login verified end-to-end
