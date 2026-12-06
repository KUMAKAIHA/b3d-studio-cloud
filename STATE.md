# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 12:50 CST

## MILESTONE 36: a dead entry point removed, and a real risk recorded unhedged

### Dead code

`b3d_cloud_start()` was defined but never registered in `agent_calls()` — nothing
could ever call it. `bambu_network_start` maps to `b3d_start`, which already opens
both sockets:

```cpp
int b3d_start(void *)
{
    MAIN_THREAD_EM_ASM({ B3DLan.start(); });
    MAIN_THREAD_EM_ASM({ if (window.B3DCloud) B3DCloud.start(); });
    return 0;
}
```

Removed. An unused entry point that reads like it does something is worse than
absent code — the next reader will assume the cloud starts there.

### A real risk, not a defect I can fix blind

`cloud_call()` blocks on a mutex/condvar until the reply arrives. If BambuStudio
calls a cloud entry point **from its main thread**, the UI freezes for up to the
timeout (20 s).

What I checked:

```
lan_printer_agent.cpp:251  "Worker thread (PrintJob / SendJob)."   <- explicit
lan_printer_agent.cpp:191  b3d_connect_printer                     <- thread not stated
```

The official stub documents the print path as worker-thread but says nothing about
the connect path, and BambuStudio's `NetworkAgent` wrappers are called from
various places. So this may or may not bite.

**I am not "fixing" it blind.** Making `cloud_call` asynchronous would require
restructuring the return values the C ABI demands (it returns `std::string`), and
guessing wrong would trade a possible freeze for a definite breakage. The right
move is to observe it: the first UI probe after the bundle lands will show whether
clicks block. If they do, the fix is a known pattern (fire the request, return
empty, deliver the answer through the callback the app already registers).

Recorded here so it is not forgotten and not over-engineered in advance.

## Runs

```
47699226827 @ 14fc2a0   building
```

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| GUI drives the cloud path | waiting on the build |

## Next
Release -> `switch-to-release.sh` -> UI probe. If clicks freeze, apply the
async-delivery pattern; otherwise move on.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
