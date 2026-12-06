# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 21:05 CST

## MILESTONE 69: the staleness check now covers both artefacts

It only guarded the wasm build. The Docker image has the same failure mode with a
different input set, so it now checks both:

```
current HEAD: 37a0fc8a6c35

== wasm bundle ==
   latest run: #47703574660  sha=17de565f3195  status=in_progress
   SYNC: HEAD is ahead, but nothing in that range affects this artefact

== docker image ==
   latest run: #47703856546  sha=6d4186c9f43e  status=in_progress
   SYNC: HEAD is ahead, but nothing in that range affects this artefact
```

| Artefact | Inputs checked |
|---|---|
| wasm bundle | `wasm-bridge/`, `.github/workflows/wasm.yml` |
| docker image | `agentd/`, `gateway/`, `deploy/b3d-login-bridge.js`, `Dockerfile` |

### Verified the image really has the seed code

Both verdicts say "nothing in that range affects this artefact", which is only
useful if true. Checked directly:

```
$ git show 6d4186c --stat
 agentd/src/agentd.cpp | 13 ++++++++++
 docs/SEED-SESSION.md  | 70 +++++++++++++++++++
```

`6d4186c` **is** the commit carrying the seed implementation, and it is the image
run's sha. The only later commit is documentation. So the image being built contains
`B3D_AGENT_SEED` — confirmed by inspecting the commit, not by trusting the check.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, 4 concurrent sessions |
| low memory | done, ~7 MB PSS |
| CI -> Docker image | done; seed support in the running build |
| mount-free delivery | done, rehearsed |
| login | seed implemented and compiling |
| **GUI drives the cloud path** | run 47703574660 |

## Builds in flight

| Artefact | Run | sha | Contains |
|---|---|---|---|
| wasm bundle | 47703574660 | 17de565 | defects 17-20 fixed |
| docker image | 47703856546 | 6d4186c | B3D_AGENT_SEED |

## Next
Wasm Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## Blocked
A signed-in desktop config directory (path A) or a real ticket (path C).
