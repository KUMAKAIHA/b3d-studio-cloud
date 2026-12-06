# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 23:00 CST

## MILESTONE 75: session slots are no longer reused — verified with two live sessions

The isolation fix was tested the only way that counts: pre-existing occupied slots,
then two new connections, and watch which directories they get.

```
existing slots in the volume:
  s000001 s000002 s000003 s000004 s000005 s000006 s000007 s000008

open two sessions in sequence:
  session 1: handshake 101
  session 2: handshake 101

which slot did each get (newest mtime first):
  s000010   mtime=2026-12-06 21:37:56
  s000009   mtime=2026-12-06 21:37:52
  s000007   mtime=2026-12-06 19:41:25   <- untouched, from an earlier round

distinct device-ids per session:
  pid=60   device-id=afeb32ad-...
  pid=105  device-id=959a1e04-...
```

**Two new connections skipped all eight existing slots and landed on 9 and 10.**
Before the fix they would have taken s000001 and s000002 — inheriting whatever the
previous visitors left there, including a signed-in token.

The two distinct device-ids are a second, independent piece of evidence that each
session is a separate plugin instance rather than a shared one.

## Why the hole existed at all

The original code assumed session directories were fresh because they were numbered
from 1. That is true on a fresh install and false on every restart, because the
agents volume is deliberately persistent (it holds the sessions). The two facts —
"seq starts at 1" and "the volume persists" — are individually reasonable and
together were a bug.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | **fixed and verified with two live sessions** |
| low memory | done, ~7 MB PSS, passive visitor costs 0 |
| CI -> Docker image | done, auto-built on push |
| mount-free delivery | done, rehearsed |
| login | seed works; A needs a real desktop session |
| **GUI drives the cloud path** | run 47704074837 @ df2811b |

## Defect count: 24, none known to be silent now

## Next
Wasm Release -> switch-to-release.sh -> accept-b3dcloud.sh must print READY.

## Blocked
A signed-in desktop config directory (path A) or a real ticket (path C).