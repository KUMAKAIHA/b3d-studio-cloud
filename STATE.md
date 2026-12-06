# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 19:15 CST

## MILESTONE 62: cloud events could be dropped before the program was ready

`deliver()` guarded on `typeof Module === 'undefined'` and then called
`stringToNewUTF8`. In a `--pre-js`, `Module` can exist while that helper is not yet
defined, so the guard passed and the call threw inside a `try` — **the event was
silently discarded**.

Failure mode: a `cloud_event` arriving before `main()` vanishes, and the app waits
forever for a reply it already received. Nothing logs it, because the catch is
swallowing exactly the thing worth reporting.

Fixed with an explicit readiness test and a bounded queue:

```js
function programReady() {
  return typeof Module !== 'undefined'
      && typeof stringToNewUTF8 === 'function'
      && typeof Module.wxCall === 'function';
}
function deliver(obj) {
  if (!programReady()) { if (queue.length < 200) queue.push(obj); return; }
  if (queue.length) flushQueued();
  push(obj);
}
```

`B3DCloud.flush()` is exposed so the wasm side can drain it, and `B3DCloud.queued()`
lets a test assert the queue emptied rather than trusting it.

The 200 cap is deliberate: a program that never becomes ready must not grow the tab's
memory without bound.

## Defect count: 18

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 6 |
| server runtime | 2 |
| static serving | 2 |
| release gate | 1 |
| resource accounting | 1 |
| pre-js robustness | 1 |

Six of the wasm/page ones were found by reading the other side of a boundary, never
by a failing test — because every one of them fails as "nothing happens".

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
| login | documented, 3 paths |
| **GUI drives the cloud path** | run 47701277429, Build in progress (~17 min) |

## Next
Release -> `TAR=<asset> bash /opt/switch-to-release.sh`.

## Blocked
Human sign-in.
