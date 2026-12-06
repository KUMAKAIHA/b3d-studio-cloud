# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 19:00 CST

## MILESTONE 61: a throw in the pre-js could abort the wasm bootstrap

`b3d-cloud.js` is injected with `--pre-js`, which means it runs **inside the emitted
script, before `main()`**. Its module-scope line was:

```js
var url = (location.protocol === 'https:' ? 'wss://' : 'ws://') + location.host + '/cloud';
```

That is the earliest possible moment in the page's life. If `location` were
unavailable or threw, the exception would propagate out of the pre-js and **the
whole module would fail to boot** — a blank page, with the cause several layers away
from where anyone would look.

Fixed by resolving the URL inside `start()`, guarded:

```js
function socketUrl() {
  try { ... location.protocol ... location.host ... }
  catch (e) { return 'wss://localhost/cloud'; }
}
var url = null;                 // resolved on first connect
```

### Why check this at all

I compared with the official pre-js (`lan-printer-link.js`): it does everything
inside callbacks and event handlers, never at module scope. That is not an accident —
a pre-js that throws takes the module with it. My version used the riskier shape.

This fix does **not** affect the build currently running; it lowers the risk for the
next one and is committed now rather than after a blank-page report.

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
| **GUI drives the cloud path** | run 47701277429, Build in progress |

## Defect count: 17

build plumbing 5 · wasm/page integration 5 · server runtime 2 · static serving 2 ·
release gate 1 · resource accounting 1 · pre-js robustness 1

## Next
Release -> `TAR=<asset> bash /opt/switch-to-release.sh`.

## Blocked
Human sign-in.
