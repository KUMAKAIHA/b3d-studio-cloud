# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 02:00 CST

## MILESTONE 83: the ticket message is verified by interception, not by reading

`GUI_App.cpp:6026` dispatches on `{command:"user_ticket_login", data:{ticket}}`. A
wrong shape there is silent — the app simply ignores the message, exactly like nine
earlier defects. So the message was intercepted in a real browser instead of trusted:

```js
var orig = window.postMessage.bind(window);
window.postMessage = function (m, o) { if (m && m.command) captured.push(m); return orig(m, o); };
window.b3dCloudLogin("SHAPE-PROBE-TICKET");
```

Result:

```json
{"captured":[{"command":"user_ticket_login","hasTicket":true,
             "ticket":"SHAPE-PROBE-TICKET"}],
 "all":["user_ticket_login"]}
```

Three things this proves at once:

| Observation | Meaning |
|---|---|
| `command` is `user_ticket_login` | the branch the app actually handles |
| `data.ticket` carries the value | no prefix, no wrapping |
| `all` has exactly one entry | **no fabricated `studio_userlogin`** — the defect 25 regression |

That last line is the one worth having a test for. Defect 25 was precisely the bridge
inventing a success message, and this test fails loudly if it ever comes back.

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
| login ticket message | verified by interception |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next
Bundle Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A real ticket or a signed-in desktop config directory, for the final end-to-end proof.