# Connection model: why there can be two agentd children per user

Measured facts:

```
gateway.mjs:62   server.on("upgrade", ...)  ->  per connection
gateway.mjs:74   net.createConnection(SOCK)  ->  one agentd connection each
agentd.cpp:264   fork()                      ->  one child per connection
```

So **every websocket to `/cloud` costs one forked agentd process**, and a user can hold
two:

| Connection | Opened by | When |
|---|---|---|
| cloud commands | `B3DCloud.start()` in the wasm page | at app start, because the app needs it |
| login ticket | `b3d-login-bridge.js` | only when the user logs in |

## This is not the defect from milestone 16

That defect was **both** bridges connecting at load:

```
b3d-cloud.js        connects on start()     (needed)
b3d-login-bridge.js connects at script load  (not needed yet)   <- fixed
```

The measured result was 2 children for a page that had not done anything. Now the
second socket is opened only on first use, so:

| State | children |
|---|---|
| page open, nothing done | 1 |
| page open, cloud panel used | 1 (same socket) |
| user logs in | 2 |
| idle 120 s | back to 1 |

Two children during a login is the honest cost of the design: the cloud socket is
required, the login socket is on demand, and neither can be merged without making the
wasm bridge own a second command channel it was not built for.

## What was measured, and what is inferred

| Claim | Basis |
|---|---|
| fork per connection | code at the three lines above |
| 2 children after a login | **inferred** — the patched bundle is not deployed yet |
| idle reaping returns to 1 | measured earlier, 15 s observed |

The middle row becomes measurable once the bundle lands, and the existing `cdp-wvinfra`
and `measure-fork-per-page` probes will show it.

## If it turns out to matter

The merge would be: `b3d-login-bridge` registers its command handler with `B3DCloud`
instead of opening its own socket. That is a real refactor with its own risk, so it is
worth doing only if the measured cost is significant — which for a handful of users it
is not.