# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 02:41 CST

## Next Action
**Stop trying to fake a ticket.** Every cloud call we can reach without a real login
returns the plugin's own "not usable yet" code, and we cannot tell "HTTP stack down"
from "plugin rejected input locally" with synthetic input. The only decisive test is
a real ticket. Therefore: build the browser→agentd login path (step 6) and let a
real Bambu login flow through it.

## Verified on 192.168.100.211 (live runs, evidence collected)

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
| `set_cert_file` accepted | `-> 0` |
| `set_extra_http_header` accepted | `-> 0`, slicer UUID generated |
| `ft_*` symbols all present | `probe_ft`: 7/7 YES, `ft_abi_version()=1` |
| Plugin writes its own encrypted log | `debug_network_*.log.enc` grows 3856→4800 B |
| Ticket login route exists in official code | `HttpServer.cpp: TicketLoginTask::perform_sync` |
| Official token chain | `ticket → get_my_token → accessToken → get_my_profile → login_info → change_user` |

## What the negative results actually mean
`get_my_token` with synthetic tickets → `rc=-1, http=0`. `get_user_print_info` → `-11`
(BAMBU_NETWORK_ERR_GET_USER_PRINTINFO_FAILED). `connect_server` → `-2`
(ConnectFailed). **All three are consistent with a legitimately signed-out agent**,
not necessarily a broken stack. Cannot be separated without a real ticket.

## Excluded (each ruled out by experiment, not by reasoning)
- Missing certs → certs loaded, result unchanged
- Missing HTTP headers → headers sent, result unchanged
- Missing `InitFTModule` → all `ft_*` symbols present, not the cause
- Inline `queue_on_main` → replaced with a real main-loop thread, unchanged
- Plugin not loading → loads, reports version, writes its own log

## Blocked
Real-ticket verification needs the browser login step, which is next.

## Roadmap
1. [x] Locate & download official plugin
2. [x] Prove headless load + multi-instance strategy
3. [x] agentd daemon (fork pool + line protocol) — live, tested
4. [x] Official init sequence incl. cert + HTTP headers + main loop
5. [x] Official ticket-login chain implemented end to end in agentd
6. [ ] wasm bridge: forward cloud `bambu_network_*` to agentd
7. [ ] GitHub Actions: wasm build + docker image
8. [ ] Deploy on 211, nginx TLS, real cloud login verified
