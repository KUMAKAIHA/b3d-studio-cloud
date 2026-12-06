# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 17:10 CST

## MILESTONE 53: restart drill — it comes back on its own

The check that catches "it worked until the container restarted":

```
=== before ===
  agentd: 1
  resources: present
  alias: present

=== restart ===
  healthy after 2s

=== after (nothing touched by hand) ===
  agentd: 1
  alias: present
  alias target ok: 200

=== the full probe set ===
  /                       200
  /bambustudio.wasm       200
  /cloud-login/status     200
  /healthz                200
  /nothing-xyz (want 404) 404

=== entrypoint log ===
[b3d] plugin: 5 shared objects
[b3d] login bridge refreshed from image
[b3d] resources: 16 web pages
[b3d] starting agentd -> ready -> gateway -> login -> nginx
```

Four things came back unaided:

| Thing | Why it used to be fragile |
|---|---|
| the `bambu/resources` alias | it was a manual step; now created in the entrypoint and logged |
| the login bridge | a mounted site dir could carry a stale copy; now refreshed from the image at boot |
| TLS material | mounted, so it survives; the entrypoint leaves an existing pair alone |
| the agentd socket | recreated in `/run/b3d` by the entrypoint before the gateway starts |

The `resources: 16 web pages` line is the useful one: if a future bundle ships
without them, the log says so at boot instead of leaving you with silent 404s.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done, survives restarts |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done, measured end to end |
| CI -> Docker image | done |
| mount-free delivery | done |
| login | documented, 3 paths |
| **GUI drives the cloud path** | **the one open item** |

## Build

```
47701277429 @ bf1de89   Build running (~9 min in)
```

## Next
Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## Blocked
Human sign-in.
