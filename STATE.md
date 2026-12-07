# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 20:25 CST

## MILESTONE 137: 84 missing plugin symbols, counted by the app itself

The verdict script collected 130 console lines from a loaded app and found:

```
missing plugin symbols: 84
  bambu_network_connect_server
  bambu_network_refresh_connection
  bambu_network_start_subscribe
  bambu_network_stop_subscribe
  bambu_network_add_subscribe
  bambu_network_del_subscribe
  bambu_network_enable_multi_machine
  bambu_network_send_message
  bambu_network_change_user
  bambu_network_user_logout
  ... 74 more
```

**That is the size of the gap**, measured by the application rather than estimated by me.
Eighty-four calls it tries to make and cannot find. It also explains why the cloud UI in a
stock bundle does nothing: `connect_server`, `change_user` and `send_message` are all in
that list.

### The compatibility line did not appear

`m_networking_compatible=` was expected from `GUI_App::is_compatibility_version()`, but no
line matched in 130 collected console lines. So the script correctly reported:

```
VERDICT: INCONCLUSIVE - the app did not state compatibility in this run
```

Two possible reasons, and I have not distinguished them yet:

| Possibility | How to tell |
|---|---|
| the function is only called when the guide dialog opens | open the guide and watch |
| Boost log lines do not reach `console` at this level | check which severities surface |

Either way the **84 missing symbols are a better assertion than the flag**: they are many,
specific, and each name is a concrete capability the bundle lacks.

### So the acceptance criterion becomes

```
stock      -> 84 distinct missing bambu_network_* symbols
patched    -> far fewer, ideally only the 12 never implemented
```

That is measurable, and it degrades gracefully: even a partial patch shows a smaller
number, which tells us which stubs landed and which did not.

### The script is now `deploy/assert-plugin-verdict.mjs`

It runs the app, collects console output, lists the distinct missing symbols, and exits
non-zero unless the app reports the plugin compatible. On the current bundle it exits 1
with `INCONCLUSIVE` and the 84-symbol list.

## Objective status

| Requirement | Status |
|---|---|
| web BambooStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| **plugin gap, quantified** | **84 distinct missing symbols** |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| CI -> wasm bundle | run 47714180209 in progress (~62 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the bundle; re-run this script and compare the missing-symbol count.

## BLOCKED
A real ticket or a real account for sign-in.