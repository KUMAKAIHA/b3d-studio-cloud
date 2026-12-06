# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 00:35 CST

## MILESTONE 79: the ticket path works, and it found a missing symbol

Ran `b3dCloudLogin` on a bad ticket in a real browser. The important part is that
it now reports honestly:

```
{"hasLogin":true, "statusBefore":false, "returned":false, "statusAfter":false,
 "notice":"登录未完成：插件没有确认登录。"}
```

No fabricated `studio_userlogin` — the bridge asks the plugin and repeats its answer.

### What the console also said

```
[NetworkAgent.cpp:655 get_network_function] can not find function bambu_network_request_bind_ticket
[b3d] cloud connected
[b3d] 已把 ticket 交给应用，正在用官方插件完成登录…
[b3d] 登录未完成：插件没有确认登录。
```

**The app calls `bambu_network_request_bind_ticket` during login and the stub did
not have it.** With the symbol missing the flow stops right there — so even a valid
ticket would not have completed. That call only became reachable once the ticket was
routed through the app instead of around it, which is why it was invisible before.

### Fix

Signature from `NetworkAgent.hpp:104`:

```cpp
typedef int (*func_request_bind_ticket)(void *agent, std::string* ticket);
```

Implemented by forwarding to the real plugin through agentd, and registered in the
dispatch table:

```cpp
extern "C" int b3d_cloud_request_bind_ticket(void *, std::string *ticket) {
    std::string t = cloud_call("bind_ticket", "", 20000);
    if (t.empty()) return -1;
    if (ticket) *ticket = t;
    return 0;
}
```

New build: **47705898054 @ 2e65da1**.

## Defect count: 26

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 11 |
| server runtime | 5 |
| static serving | 2 |
| release gate | 1 |
| resource accounting | 1 |
| pre-js robustness | 1 |

## The pattern this round confirmed

Defect 25 (bypassing the app) and defect 26 (missing symbol) are cause and effect.
As long as the bridge faked the login, the app’s real login path was never executed,
and the missing symbol could not surface. **Fixing the dishonesty exposed the bug.**

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| login | ticket goes through the app; bind-ticket symbol added |
| **GUI drives the cloud path** | run 47705898054 @ 2e65da1 |

## Next
Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real ticket or a signed-in desktop config directory.