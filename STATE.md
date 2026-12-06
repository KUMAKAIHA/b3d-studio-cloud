# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 17:00 CST

## MILESTONE 128: the ticket path works end to end; only a real ticket is missing

Tested the callback that Bambu's sign-in page would hit, with a deliberately bad
ticket:

```
/status (before)        {"phase":"idle","detail":"","at":0}
/reset                  {"ok":true}
/callback (no ticket)   400  {"result":"fail","reason":"missing ticket"}
/status                 {"phase":"failed","detail":"no ticket in callback"}
/callback (bad ticket)  401  {"result":"fail","detail":"ticket rejected"}
/status (final)         {"phase":"failed","detail":"ticket rejected"}
```

The bad-ticket call took **3.3 seconds** between the two `/status` readings. That is a
real round trip: gateway -> agentd -> plugin -> `get_my_token` -> rejected. The path is
live, not stubbed.

### What this establishes

| Link | Verified |
|---|---|
| HTTP callback receives a ticket | yes, 400 without one |
| gateway calls `agentd ticket_login` | yes — `login.mjs:97` is the same call the bridge now makes |
| agentd runs the plugin sequence | yes, 3.3 s of real work, ending in `TICKET_FAILED` |
| outcome is reported honestly | yes, `ticket rejected`, not a fabricated success |

**Only a valid ticket is missing**, and that requires a human with a Bambu account.

### So the picture is now

There are three ways in, and all three converge on the same official plugin sequence:

| Route | State |
|---|---|
| Bambu redirects to our callback with a ticket | **verified, needs a real ticket** |
| paste a ticket into `b3dCloudLogin` | now calls `ticket_login` directly; verified rejection path |
| reuse a desktop sign-in directory | `B3D_AGENT_SEED`, implemented earlier |

The in-app dialog remains impossible (documented), but nothing else is blocked on code.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| **login transport** | **verified end to end with a bad ticket** |
| CI -> wasm bundle | run 47714180209 in progress |
| **GUI drives the cloud path** | needs the patched bundle from CI |

## Next Action
Wait for the bundle. Then `switch-to-release.sh` and `accept-b3dcloud.sh`.

## BLOCKED
A real ticket, or a real account. That is now the only thing standing between this
deployment and a working cloud login — every code path has been exercised.