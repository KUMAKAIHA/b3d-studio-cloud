# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 16:10 CST

## MILESTONE 49: one page load was costing two agentd children

The gateway forks **one child per websocket connection**. Two bridges in the page
each opened their own socket at load:

| Bridge | When it connected |
|---|---|
| `b3d-cloud.js` (wasm side) | on `B3DCloud.start()` |
| `b3d-login-bridge.js` (injected) | eagerly, at script load |

Measured with one real browser tab open:

```
baseline (idle):  1 agentd process
during page load: 2 agentd processes
```

That is a second fork, a second plugin load, and a second ~7 MB of PSS — per user,
for no benefit.

### Fix

The login bridge no longer connects at load. It connects on first use:

```js
// No socket() here on purpose - see socket(). The bridge connects on first use.
log('login bridge ready (lazy) ->', CLOUD_URL);
```

Verified in the served file after deploying the rebuilt image:

```
eager call present (want 0): 0
lazy notice present (want 1): 1
```

### Why not merge the two bridges into one socket

I considered having the login bridge subscribe to `B3DCloud`'s socket. It needs a
callback registry on both sides, a shared id space, and a fallback for when the
wasm bridge is absent — more moving parts, and the wasm bridge is absent on exactly
the bundles we are still running. **Lazy connection gets the same memory result
with one line.** If the two ever need to share state, that is a separate design.

## Memory model, final form

| State | agentd children | Note |
|---|---|---|
| idle, no tab open | 1 | the parent |
| one tab open, no cloud call yet | 1 | lazy bridge adds nothing |
| one tab, cloud call made | 2 | one for the wasm bridge, one for the login bridge |
| children after 120 s idle | 1 | idle reaping drops them |

So a user costs **one** extra process while actively using the cloud panel, and
returns to baseline when idle.

## Defect count: 16

build plumbing 5 · wasm/page integration 5 · server runtime 2 · static serving 2 ·
release gate 1 · resource accounting 1

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done, per-process |
| low memory | done, ~7 MB PSS and now no duplicate fork |
| CI -> Docker image | done |
| mount-free delivery | done |
| login (paths A/B/C) | documented; A recommended |
| GUI drives the cloud path | waiting on wasm run 47701277429 |

## Next
Release -> `switch-to-release.sh` -> `hasB3DCloud` must flip to `"function"`.

## Blocked
Human sign-in.
