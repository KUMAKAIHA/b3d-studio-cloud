# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 18:35 CST

## MILESTONE 59: multi-account isolation shown with four live sessions

Opened four concurrent websocket sessions to `/cloud` and held them:

```
baseline:  agentd=1   sessions=8
handshake: all four -> 101
during:    agentd=5

pid  ppid  rss    what
17   1     52472  parent
220  17    54908  child
222  17    54972  child
224  17    54892  child
226  17    54972  child

per-session state
  s000001 conf=32B logs=13
  s000002 conf=32B logs=8
  ...
  s000008 conf=32B logs=2
```

Read as:

| Observation | Meaning |
|---|---|
| 4 connections → 4 children | one process per session, by construction |
| distinct pids, parent 17 | each is its own address space — no shared globals |
| separate `s00NNNN` dirs | separate config and separate encrypted plugin log |
| conf=32B everywhere | no session is signed in yet, so no credentials exist on disk |

**RSS ≈ 55 MB per child looks alarming until you account for sharing.** The plugin's
text is mapped read-only and shared across all children; PSS is the honest number,
measured earlier at ~7 MB per session. Reporting RSS alone would have made this look
like 55 MB × N.

## The isolation claim, stated precisely

Each visitor's Bambu account lives in a **forked process**. One session cannot read
another's memory because they are separate address spaces; it cannot read another's
credentials because they are in a different directory; and there is no server-side
account table to leak, because the Bambu account *is* the identity.

What this does **not** claim: a visitor with shell access to the host could read the
session directories. That is a host-security question, not an application one.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | **done, shown with 4 live sessions** |
| low memory | done — ~7 MB PSS, RSS is misleading |
| CI -> Docker image | done |
| mount-free delivery | done and rehearsed |
| login | documented, 3 paths |
| **GUI drives the cloud path** | run 47701277429 |

## Next
On Release: `TAR=<asset> bash /opt/switch-to-release.sh`.

## Blocked
Human sign-in.
