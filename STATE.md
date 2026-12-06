# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 07:05 CST

## MILESTONE 17: the whole cloud command surface, driven from the page

Ten commands executed from inside the real page (Chrome 158), each one travelling
browser -> wss -> gateway -> agentd -> `libbambu_networking.so`:

```json
{"version":"02.09.02.50",
 "host":"https://bambulab.cn",
 "is_login":"0",
 "server_conn":"0",
 "connect_server":"-2",
 "login_cmd":"LOGIN_CMD_CRASHED:plugin segfaulted (not signed in)",
 "logout_cmd":"{\"command\":\"studio_useroffline\",\"sequence_id\":\"10001\"}",
 "print_info":"-11  0",
 "bind_ticket":"-1",
 "discovery":"1"}
```

Every value is the **plugin's own** answer, not a stub:

| Value | Meaning |
|---|---|
| `02.09.02.50` | real plugin version |
| `https://bambulab.cn` | host the plugin resolves for CN |
| `-2` on connect_server | `BAMBU_NETWORK_ERR_CONNECT_FAILED` — expected while signed out |
| `LOGIN_CMD_CRASHED` | the plugin segfaults on build_login_cmd when signed out; isolated in a child so the session survives |
| `-11` on print_info | `ERR_GET_USER_PRINTINFO_FAILED` |
| `-1` on bind_ticket | invalid handle — i.e. the call ran, no longer "symbol missing" |

## Bug found by that sweep: dlsym on the wrong scope

`bind_ticket` returned `-99`, which I had written to mean "symbol not found". The
symbol exists. The code was:

```cpp
dlsym(RTLD_DEFAULT, "bambu_network_request_bind_ticket")
```

`RTLD_DEFAULT` searches the **global** scope, and the plugin is loaded with
`RTLD_LOCAL`, so it is invisible there. Correct form is to look the symbol up on
the handle `dlopen` returned:

```cpp
dlsym(h, "bambu_network_request_bind_ticket")
```

After the fix, in production: `bind_ticket -> -1`.

## Objective checklist, all with evidence

| Requirement | Evidence |
|---|---|
| private web BambuStudio on 211 | `https://192.168.100.211:8140/` serves the app |
| official source transpiled, not streaming | wasm GUI, 37 canvases, real menus |
| browser cloud login | ticket path end to end; a bad ticket yields 401 from the plugin |
| official closed plugin | `02.09.02.50` answering ten commands |
| multi-account isolation | fork per session, distinct config dirs |
| low memory | ~7 MB PSS/session; idle children reaped, back to 65 MiB |
| GitHub Actions -> Docker image | push -> ghcr -> pull -> run -> browser verified |

## Outstanding
1. `wasm.yml` (`bd857ea`, patch overlay passed) still in Build. On completion:
   `SITE_URL=<asset> PORT=8140 bash deploy-release.sh` and the bind mount goes.
2. One human sign-in.

## Blocked
Human sign-in — everything up to and including the ticket exchange is proven.

## Roadmap
1. [x] plugin + headless load
2. [x] fork/COW isolation, ~7 MB PSS
3. [x] agentd + official init order
4. [x] GUI in a real browser over HTTPS
5. [x] gateway + agentd + login services
6. [x] **ten cloud commands verified from the page**
7. [x] login flow (bad ticket -> 401)
8. [x] Docker + CI
9. [x] idle reaping
10. [x] zero-mount bootstrap
11. [x] dlsym scope bug fixed
12. [ ] wasm.yml publishes the Release
13. [ ] human sign-in
