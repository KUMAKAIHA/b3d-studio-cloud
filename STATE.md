# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-09 08:35 CST

## MILESTONE 146: production config matches the repo, but its image does not

The container has been running since the gzip change was copied in by hand. Checked the
hashes:

```
container /etc/nginx/sites-available/b3d  83f64fb7d73df2d2...468c
repo      deploy/nginx-docker.conf        83f64fb7d73df2d2...468c
```

**Identical.** So what users get right now is correct — the 163 MB payload is real.

What is not right is the relationship between the container and its image:

```
container image   b05b973f6d9e   (built before the gzip commit)
config in use     the repo version, copied in afterwards
```

A restart keeps it (the file is in the container's writable layer). A `docker rm` + `run`
from the same image loses it. That is a fragile state, not a lie — but worth stating plainly
so nobody assumes the image alone reproduces 163 MB.

### What fixes it

The next docker build that carries the config, verified by the hash assertion added last
round. A build is running now on `464021a`; if the assertion passes, the image provably
contains this file and a re-create becomes safe.

### Current pipeline state

| Pipeline | Commit | State |
|---|---|---|
| wasm bundle | `061f2bc` | in progress (~5 min of ~90) — Build and Package already succeeded once, this run tests the Publish fix |
| docker image | `464021a` | in progress — tests the config-hash assertion |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable, 163 MB first load |
| full GUI, native HTML | wizard, plater, preview, slice |
| slicing works | 152 layers, 1.22 m, 10m37s |
| end-to-end UI script | reproducible |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 52 MB idle, exact reclamation |
| CI -> Docker image | green; config-hash assertion now guards cache staleness |
| CI -> wasm bundle | Build+Package succeeded once; Publish fix under test |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Watch both runs. On the wasm release: switch, accept, assert-stub-coverage (16 -> 0), e2e-ui.

## BLOCKED
A real ticket or a real account for sign-in.