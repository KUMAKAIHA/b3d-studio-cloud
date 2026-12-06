# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 12:20 CST

## MILESTONE 34: defects 9 and 10 — the request/reply loop was broken twice

Both found by walking the round trip by hand rather than trusting that
"the code looks right".

### 9. Reply id type

C++ side (`b3d_lan_incoming`):

```cpp
if (m.contains("id") && m["id"].is_number_integer()) { ... g_waiters.find(...) }
```

JS side after my relay change:

```js
var parts = line.split('\t');
ws.send(JSON.stringify({ id: parts[0], ... }));   // parts[0] is a STRING
```

`"7"` is not `is_number_integer()`. Every reply would fall through the type test
and every cloud call would time out. Fixed with `parseInt`.

### 10. Relayed replies had no receiver

Even with the right type, the reply handler was:

```js
if (m.type === 'reply') {
  var cb = pending[m.id];
  if (cb) { ...; return; }
}
```

A relayed request never creates a `pending` entry (its waiter is in the wasm), so
the reply hit the `if` as false and was **silently dropped**. Fixed by handing
non-page replies back through `b3d_lan_incoming` with a numeric id, which is where
`cloud_call`'s `next_answer()` is waiting.

Together these two mean the very first cloud call from the app would have hung.
Neither produces an error anywhere.

## Ten defects

| # | Defect | Failure mode |
|---|---|---|
| 1–5 | build plumbing | patch/bundle silently wrong |
| 6 | `Module._fn()` vs `wxCall` | events never arrive |
| 7 | hand-rolled UTF-8 marshalling | leak / double free |
| 8 | cloud ops sent to `B3DLan` | requests dropped |
| 9 | string id vs `is_number_integer` | replies never matched |
| 10 | relayed replies had no receiver | replies dropped |

**All ten are invisible in a green pipeline.** 6–10 were found by reading the
other side of a boundary, not by running anything.

## Runs

| Run | sha | Why cancelled |
|---|---|---|
| 47698977776 | dddb20d | ops to B3DLan |
| 47699104172 | bd5ce84 | id type + reply receiver |
| **47699226827** | **14fc2a0** | building, ten fixes in |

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
| GUI drives the cloud path | waiting on run 47699226827 |

## Next
Release -> `switch-to-release.sh` -> UI probe.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
