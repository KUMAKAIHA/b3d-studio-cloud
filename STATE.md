# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 19:45 CST

## MILESTONE 64: nineteen defects, and the new one silently broke login feedback

All seven cloud callback setters read:

```cpp
extern "C" int b3d_cloud_set_user_login_fn(void *a, OnUserLoginFn fn)
{ if (g_cloud) g_cloud->on_user_login = fn; return 0; }
```

`g_cloud` is only created when a `cloud_event` arrives. The app registers its
callbacks during **startup**, before any cloud traffic — so `g_cloud` is null,
the `if` is false, and **the callback is discarded while the function still returns 0
(success)**.

Consequence: the app would log in successfully and never be told. `on_user_login`,
`on_server_connected`, `on_message` — all silently unregistered.

Fixed with a lazy accessor used by every setter:

```cpp
static CloudAgent *ensure_cloud() { if (!g_cloud) g_cloud = new CloudAgent(); return g_cloud; }
```

Verified the definition order is legal: `struct CloudAgent` at line 115,
`ensure_cloud` at 392, all eight call sites after it.

### Why this one is worth highlighting

A setter that returns 0 means "stored". Returning 0 while dropping the value is the
worst possible contract: the caller has no way to know. This is the same failure
family as the nginx fake 200 and the swallowed pre-js exception — **success reported,
work not done**.

## Defect count: 19

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 7 |
| server runtime | 2 |
| static serving | 2 |
| release gate | 1 |
| resource accounting | 1 |
| pre-js robustness | 1 |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, 4 concurrent sessions |
| low memory | done, ~7 MB PSS |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| login | path A tooling verifies state |
| **GUI drives the cloud path** | run 47701277429, Build in progress (~18 min) |

## Next
Release -> `TAR=<asset> bash /opt/switch-to-release.sh`.

## Blocked
Human sign-in.
