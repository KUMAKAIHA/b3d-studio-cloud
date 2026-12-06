# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 01:00 CST

## MILESTONE 80: two parsing defects in the bind-ticket path

Adding the missing symbol exposed how loosely its replies were being read.

### Defect 27 — the ticket contained the rc prefix

`agentd.cpp:629` answers `bind_ticket` with `"<rc>\t<ticket>"`. My implementation
assigned that whole string to `*ticket`, so the app would have built:

```
https://bambulab.cn/api/sign-in/ticket?to=...&ticket=0%09realticket
```

A malformed ticket, in a URL, with a valid ticket inside it. Now the fields are
parsed and `rc` is honoured, so a failed request returns the failure instead of
passing junk upward.

### Defect 28 — a failed login could read as signed in

`agentd.cpp:547` answers `ticket_login` with `"<rc>\t<0|1>\t<json>"`. The old check:

```cpp
g_cloud->logged_in = r.find("\t1\t") != std::string::npos;
```

matches the middle field, which looks right — **but it also matches when `rc` is
non-zero**, because the pattern does not care which field the 1 is in. A failed
`change_user` could therefore be reported as a successful login. Now the second
field is parsed explicitly.

### Why both were invisible

Neither could fire before, for the same reason:

1. `request_bind_ticket` was missing, so defect 27 code never ran;
2. `b3dCloudLogin` faked the success message, so nobody looked at what
   `ticket_login` actually returned.

Fixing the honesty keeps uncovering what the dishonesty hid.

## Defect count: 28

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 13 |
| server runtime | 5 |
| static serving | 2 |
| release gate | 1 |
| resource accounting | 1 |
| pre-js robustness | 1 |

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
| login | bind-ticket added; both reply formats now parsed strictly |
| **GUI drives the cloud path** | new wasm run on 97713d0 |

## Next
Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real ticket or a signed-in desktop config directory.