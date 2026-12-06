# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 21:55 CST

## MILESTONE 72: the escaping fix is live and the protocol still works

Deployed image 87dbf57 and verified the fix is inside it, not just in git:

```
running image        sha256:87dbf57bd112    (built about a minute earlier)
b3d-agentd strings   contains B3D_AGENT_SEED          -> 1
gateway.mjs          contains "unesc"                 -> 3
```

Then exercised the socket with a command whose reply carries tab-separated fields
(print_info), and asked two plain commands afterwards:

```
version -> "02.09.02.50"
host    -> "https://bambulab.cn"
```

Both answers intact means the record stream did not desynchronise - with the old
code a payload containing a delimiter would have shifted every later reply.

```
/                       200
/favicon.ico            200
/cloud-login/status     200
/healthz                200
```

## Three claims, kept separate

| Claim | Evidence |
|---|---|
| the escaping code is in the running image | strings/grep on the deployed container |
| the protocol still works after the change | two commands answered correctly |
| a newline-bearing payload is now safe | **not proven** - I would need to inject such a reply, which no current command produces |

The third is the honest limit: correct by construction, normal path verified, and
the exact condition it guards against was not forced.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, 4 concurrent sessions |
| low memory | done, ~7 MB PSS |
| CI -> Docker image | done, auto-built on push |
| mount-free delivery | done, rehearsed |
| login | B3D_AGENT_SEED live and in the binary |
| **GUI drives the cloud path** | run 47704074837 @ df2811b |

## Next
Wasm Release -> TAR=<asset> bash /opt/switch-to-release.sh -> accept-b3dcloud.sh
must print READY.

## Blocked
A signed-in desktop config directory (path A) or a real ticket (path C).