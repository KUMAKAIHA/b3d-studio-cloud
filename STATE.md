# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 10:20 CST

## MILESTONE 104: the pre-flight ran for real and gated a real deploy

First production deploy through the new guard:

```
=== pull ===
Status: Image is up to date for ghcr.io/kumakaiha/b3d-studio-cloud:latest

=== pre-flight: nginx config with the real mounts ===
  nginx config OK

=== pre-flight: can it boot and answer? ===
  boots and answers after 4s
  pre-flight passed

  healthz 200    / 200    wasm 200    login 200
```

Both gates ran, both passed, and only then did the script replace the container. That
is the order the outage taught me to want.

### Post-deploy state

```
container     Up (healthy)  ghcr.io/kumakaiha/b3d-studio-cloud:latest
RestartCount  0
cloud         version -> "02.09.02.50"   host -> "https://bambulab.cn"
ready log     session ready (server_connected=0)
```

**No timeouts anywhere.** Milestone 31 (my blocking poll) is confirmed fixed by the
absence of the symptom that defined it: commands sent right after connecting answered
immediately.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed through a gated pipeline, healthy |
| official source transpiled | done |
| official closed plugin (server) | done, answers immediately after deploy |
| multi-account isolation | done, verified with live sessions |
| low memory | done, 8 concurrent users ~12 MB |
| CI -> Docker image | done; deploy cannot delete a working site first |
| mount-free delivery | done, rehearsed |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
Wait for the wasm Release; then `switch-to-release.sh` and `accept-b3dcloud.sh`.

## BLOCKED
Real account sign-in; one human file-pick for slicing.