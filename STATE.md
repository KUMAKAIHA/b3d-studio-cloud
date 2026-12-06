# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 20:15 CST

## MILESTONE 66: caught a build that would have shipped known defects

The running build was on `bf1de89`. Four commits landed after it, all touching code
that goes **into the wasm bundle**:

```
 wasm-bridge/b3d-cloud.js          | 59 +++++++++++++++++++++++++++----
 wasm-bridge/lan_printer_agent.cpp | 31 +++++++++++++++------
```

Those four are defects 17–20 — the pre-js throw, the dropped events, and the two
callback-setter bugs. **A successful build of `bf1de89` would have produced a bundle
carrying all four.**

Cancelled it and re-triggered on `17de565`:

```
47701277429 @ bf1de89   cancelled (19 min in, superseded)
47703574660 @ 17de565   in progress
```

Cancelling cost 19 minutes of a build that could not have been used. Finishing it
would have cost the same 19 minutes **plus** a switch, a browser session, and a
debugging round on defects I had already fixed in source.

## The process failure behind it

I kept editing wasm sources while a wasm build was running. That is fine for the
Docker image (1 minute) and wrong for a 50-minute artefact. Added
`deploy/check-build-sync.sh`:

```
current HEAD: 17de565f3195
latest wasm run: #47703574660  sha=17de565f3195  status=in_progress
SYNC: the build is on the current commit
```

It compares the newest run's sha with HEAD, and when they differ it prints the
commits the artefact would miss plus the exact commands to fix it. Run it before
waiting on any bundle.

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
| **GUI drives the cloud path** | run 47703574660 |

## Next
Wait for 47703574660 -> Release -> `switch-to-release.sh`.

## Blocked
Human sign-in.
