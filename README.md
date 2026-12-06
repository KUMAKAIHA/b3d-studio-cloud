# b3d-studio-cloud

Private web BambuStudio that keeps the **official closed-source network plugin**
(`libbambu_networking.so`) and therefore keeps **real Bambu Cloud login**.

Browser → WebSocket → per-user native agent (real plugin) → Bambu Cloud.

## Why this exists

`boolean3d/slicers.wasm` proved BambuStudio can be compiled to WebAssembly and run
as a native HTML app. But it deliberately **replaces** the closed plugin with a
LAN-only stub (`-Wl,--wrap=dlopen`) implementing 44 `bambu_network_*` symbols with
no login, no cloud, no bind.

This project keeps the wasm GUI and puts the **real** plugin back, on the server.

## Hard constraint discovered by experiment

`bambu_network_create_agent()` is a **process-wide singleton**: calling it three
times returns the *same* pointer three times. So one process = one Bambu account.
Multi-user therefore requires one process per user.

## Measured solution: fork() + copy-on-write

| Step | RSS |
|---|---|
| parent `dlopen` plugin (64 MB file) | 52.9 MB |
| each forked child (+own agent, started) | +2.6 MB |

`fork()` after `dlopen` gives every end user their own address space — hence their
own singleton, own config dir, own Bambu account — while the 64 MB of plugin text
and rodata stays shared read-only across all of them.

**Result: no separate account system is needed.** The user's Bambu account *is*
the identity. No multi-tenant admin panel, no server-side credential store, no way
for one visitor to see another visitor's printers.

## Layout

```
agentd/          native agent host (dlopen plugin, fork per session)
  plugin_abi.hpp minimal ABI surface of the closed plugin
  smoke_test.cpp proves single-instance + crash points
  fork_probe.cpp proves COW isolation and measures RSS
```

## Verified facts

- `02.09.02.50` plugin (linux x86-64) downloads unauthenticated from
  `public-cdn.bblmw.com` via
  `GET /v1/iot-service/api/slicer/resource?slicer/plugins/cloud=02.09.02.00`
- `dlopen(RTLD_LAZY)` succeeds headless; `get_version()` returns `02.09.02.50`
- `create_agent()` returns an identical pointer on every call → singleton
- `build_login_cmd()` segfaults when not logged in → must be guarded
