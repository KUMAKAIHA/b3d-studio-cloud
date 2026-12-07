# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 20:55 CST

## MILESTONE 138: the acceptance target is 16, not 0

`deploy/assert-stub-coverage.mjs` reads the stub's exported names from the source and
compares them against what the running app reports it could not find.

Baseline, current stock bundle:

```
stub table owns 61 names
reported missing total   : 85
  of which the stub OWNS : 16   <- must be 0 when patched
  outside the table      : 69   <- allowed to remain
VERDICT: FAIL - the app missed 16 symbol(s) the stub defines
```

### Why 16 and not 85

Both numbers are real and they measure different things:

| Number | What it says |
|---|---|
| 85 | every name the app asked for and did not get, this run |
| **16** | the ones the **stub says it can answer** and still did not |

The 69 outside the table are names the stub never intended to provide: mall, HMS
snapshots, AMS sync, region. The app degrades those gracefully by design.

**So the acceptance question is not "is the missing count zero" — it is "does the stub
answer for its own names".** 16 -> 0 is a pass; 85 -> 20 with 16 still broken is a fail,
even though the number looks better.

### The 16, named

```
bambu_network_connect_server        bambu_network_send_message
bambu_network_refresh_connection    bambu_network_change_user
bambu_network_start_subscribe       bambu_network_user_logout
bambu_network_stop_subscribe        bambu_network_get_user_name
bambu_network_add_subscribe         bambu_network_get_user_avatar
bambu_network_del_subscribe         ... 6 more
bambu_network_enable_multi_machine
```

These are the cloud session essentials — connect, refresh, subscribe, send, change user.
Exactly what a patched bundle must light up.

### The check is self-maintaining

It parses the table from `lan_printer_agent.cpp` each run. If the stub grows, the owned
list grows with it and the assertion tracks it, rather than testing a hardcoded list that
drifts.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| **acceptance baseline** | **16 owned symbols missing; target 0** |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| CI -> wasm bundle | run 47714180209 in progress (~66 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the bundle; run assert-stub-coverage.mjs and expect 16 -> 0.

## BLOCKED
A real ticket or a real account for sign-in.