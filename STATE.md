# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 19:30 CST

## MILESTONE 63: the sign-in helper was the kind of tool I keep criticising

`deploy/inject-session.sh` copied a config directory and printed success. It never
asked the plugin whether that directory was actually signed in. **Copying files is
the easy half; `is_login() == 1` is the only claim that matters.**

Rewritten to do three things in order:

1. **Inspect the source** — report the `BambuNetworkEngine.conf` size and say plainly
   that 32 bytes is the *signed-out* size, so a user who points it at a fresh
   `~/.config/BambuStudio` finds out immediately instead of deploying nothing.
2. **Stage it on the server** under `/opt/b3d/container-agents/preseed-<ts>`.
3. **State the verification step** rather than implying completion: copy into a
   session dir, open the app, confirm `b3dCloudStatus()` returns true.

The 32-byte threshold is measured, not guessed — every session directory observed on
production has exactly 32 bytes and none is signed in.

## Why this is the right level of automation

I cannot complete path A myself: it needs a GUI machine and a real account. What I
*can* do is remove every step after that, and make the one step I cannot do
self-checking. A tool that reports "staged, now verify X" is honest; one that reports
"done" would have let you believe a signed-out directory had worked.

## Defect count: 18 (no new code defect this round)

| class | count |
|---|---|
| build plumbing | 5 |
| wasm/page integration | 6 |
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
| login | path A tooling now verifies state; B and C documented |
| **GUI drives the cloud path** | run 47701277429, Build in progress |

## Next
Release -> `TAR=<asset> bash /opt/switch-to-release.sh`.

## Blocked
Human sign-in (path A needs a desktop session; B needs redirect verification).
