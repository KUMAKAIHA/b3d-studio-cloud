# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 08:50 CST

## MILESTONE 100: my own fix made it worse, and the measurements said so

Milestone 98 replaced an immediate `ready` with a poll that waited for
`is_server_connected`. Milestone 99 got the code into the image. The result:

```
version           -> "timeout"
server_connected  -> "timeout"
connect_server    -> "-2"        <- this one answered
host              -> "timeout"
```

The tell is that `connect_server` replied while the others timed out: the process was
alive and handling one command, but the others never came back. The poll sleeps up to
10 s **before** the read loop starts, so every command sent in the first seconds of a
session sat unanswered.

**The "fix" for a cold-start timeout introduced a worse one.** Before it, the first
call returned `""` once; after it, the first ten seconds were dead.

### Reverted to non-blocking, with the reason recorded in the code

```cpp
if (api.connect_server && api.is_server_connected && !api.is_server_connected(agent))
    api.connect_server(agent);          // start it, do not wait
std::string ver = api.get_version ? api.get_version() : "?";
LOG("session ready (server_connected=%d)", ...);
send_event("ready", ver);
```

Now `ready` means "the session is up and the connection has been requested", and the
log states the connection state so a cold start is visible rather than blocking.

Compiled: **errors=0**. Needs an image rebuild to reach production.

### What I should have done differently

The original symptom was one empty answer on the first call after a restart. A 10 s
blocking wait is a wildly disproportionate response to that — and I did not test it
against the case it would obviously break (a command sent immediately after
connecting). The probe for that already existed; I just did not run it before
committing.

## Defect count: 31

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 13 |
| server runtime | 8 |
| static serving | 2 |
| release gate | 1 |
| resource accounting | 1 |
| pre-js robustness | 1 |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done; readiness now non-blocking |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
Rebuild image -> deploy -> run the existing probe to confirm no timeouts.

## BLOCKED
Real account sign-in; one human file-pick for slicing.