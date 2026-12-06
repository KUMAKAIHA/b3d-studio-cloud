# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 08:00 CST

## MILESTONE 98: "ready" was a lie, and it caused the cold-start timeout

The code did this:

```cpp
if (api.start) api.start(agent);          // returns immediately
std::string ver = api.get_version ? api.get_version() : "?";
send_event("ready", ver);                 // announced here
```

`api.start()` only *kicks off* the plugin. It then sets up TLS, reads its config and
opens its server socket — asynchronously. So `ready` was emitted while the plugin was
still coming up, and the first `cloud_call` after a cold start hit that window and
timed out.

That is exactly the symptom seen after the restart drill: first call answered `""`,
every later one was fine. I had written that off as a "cold-start effect". It was —
but it was **my** announcement being premature, not something inherent.

### Fix

Poll until the plugin answers, bounded so a genuinely broken plugin does not hang the
session:

```cpp
for (int i = 0; i < 40; ++i) {                 // up to ~10 s
    if (api.is_server_connected(agent)) break;
    if (api.connect_server && first call) api.connect_server(agent);
    nanosleep(250 ms);
}
LOG("session ready (server_connected=%d)", ...);
send_event("ready", ver);
```

Now `ready` means "the plugin answers", and the log records what state it settled in
so a slow start is visible instead of silent.

Compiled: `g++ -fsyntax-only` -> **errors=0**. The change is in `agentd/`, so an image
rebuild carries it; the wasm build is unaffected.

## Defect count: 30

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 13 |
| server runtime | 7 |
| static serving | 2 |
| release gate | 1 |
| resource accounting | 1 |
| pre-js robustness | 1 |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done; ready now means ready |
| multi-account isolation | done, deployed |
| low memory | done |
| CI -> Docker image | done, self-pruning |
| mount-free delivery | done, rehearsed |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
Wasm Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## BLOCKED
Real account sign-in; one human file-pick for slicing.