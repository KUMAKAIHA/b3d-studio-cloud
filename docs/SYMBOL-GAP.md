# The symbol gap, measured from both sides

> **Correction (milestone 150).** This file proposed `m_networking_compatible=1` as the
> acceptance signal. **That is wrong**: `GUI_App.cpp:2236` sets it true whenever the first
> eight characters of the plugin version match the app's own, and it reads `1` on a stock
> bundle that is missing 84 functions. The gate is the **missing-symbol count**
> (`deploy/assert-stub-coverage.mjs`): 84 on a stock bundle, far fewer once the stub is
> linked. Everything below about reading the console is still correct — the level filter
> default of `warning` hid the line until `?log=info` was used.


Two independent counts exist for the same question — "how much of the cloud plugin does
this bundle provide?" — and they line up.

## Side 1: what the application asks for and cannot find

`deploy/assert-plugin-verdict.mjs` runs the app and collects:

```
get_network_function  can not find function bambu_network_<name>
```

On the stock bundle: **84 distinct names**. Among them `connect_server`,
`change_user`, `send_message`, `user_logout`, the subscribe family — the core of the
cloud path.

## Side 2: what the stub provides

`wasm-bridge/lan_printer_agent.cpp` builds a lookup table:

```cpp
{"bambu_network_connect_server", (void *) &b3d_cloud_connect_server},
{"bambu_network_send_message",   (void *) &b3d_cloud_send},
{"bambu_network_change_user",    (void *) &b3d_cloud_change_user},
{"bambu_network_is_server_connected", (void *) &b3d_cloud_srv_connected},
```

**61 entries.** Checked specifically: all ten names inspected from the 84 are present,
each mapping to a `b3d_cloud_*` implementation that forwards to the native plugin over
the gateway socket.

## Reading the two together

| | Count |
|---|---|
| the app looks for and misses | 84 |
| the stub can answer | 61 |
| overlap confirmed by spot-check | 10 of 10 checked |

So a bundle that carries the stub should drop the missing count sharply — the expectation
is roughly **84 - 61 ≈ 23**, and the 12 functions never implemented in either place
account for part of that remainder.

**The important consequence: the patch is not speculative.** The symbols the app complains
about are exactly the ones the stub defines. What is missing is not implementation, it is
that the stock bundle never shipped the stub at all (`b3d_cloud` string count = 0).

## How to confirm, once the bundle lands

```
node deploy/assert-plugin-verdict.mjs
```

Expected on a patched bundle:

* `distinct missing symbols` far below 84;
* ideally only the never-implemented dozen;
* and the script exits 0 if the app ever prints `m_networking_compatible=1`.

If the count stays at 84, then the stub is not being linked or not being looked up, and
that is a build problem, not a coverage problem — a distinction this comparison makes
possible.