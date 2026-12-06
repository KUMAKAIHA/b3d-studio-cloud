# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 01:45 CST

## MILESTONE 82: protocol change regression-tested in a real browser

The gateway sanitisation touched the wire between page and agentd, so the whole
cloud surface was re-run in real Chrome against production:

```json
{"version":"02.09.02.50", "host":"https://bambulab.cn", "is_login":"0",
 "server_conn":"0", "connect_server":"-2",
 "login_cmd":"LOGIN_CMD_CRASHED:plugin segfaulted (not signed in)",
 "logout_cmd":"{...studio_useroffline...}", "print_info":"-11\t0\t",
 "bind_ticket":"-1\t", "discovery":"1"}
```

Identical to the pre-change baseline, including the tab-separated payloads
(`print_info`, `bind_ticket`) that the sanitisation could have damaged. The two
tabs in `"-11\t0\t"` survived because the payload is the last split field and was
deliberately left alone.

That is the check that matters for this change: not "does login work" (it cannot,
nothing is signed in) but "did I break the protocol while fixing it".

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done, protocol verified after the change |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done, deployed |
| mount-free delivery | done, rehearsed |
| login | bind-ticket added; reply formats strict |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## What is left, stated once

The deployed bundle is the stock stub — its `b3d_cloud` string count is 0 — so the
app’s own NetworkAgent cannot resolve cloud functions and no in-app cloud call can
work yet. Everything behind that is measured and deployed. The bundle under
construction is the last piece.

## Next
Bundle Release -> `TAR=<asset> bash /opt/switch-to-release.sh` -> `accept-b3dcloud.sh`
must print READY.

## Blocked
A real ticket or a signed-in desktop config directory, for the final login proof.