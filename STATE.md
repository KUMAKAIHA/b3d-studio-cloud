# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 11:00 CST

## MILESTONE 29: the mount-free delivery path is proven end to end

The CI bundle is not ready, but the **delivery mechanism** can be validated now —
and was, with the bundle that exists today, on a spare port:

```
=== 1. serve the bundle ===
  served=200 bytes=166802248

=== 2. run a container with NO site mount ===
  up after 6s

=== 3. mounts ===
volume:...->/opt/b3d/www                    <- anonymous, not a host path
bind:/opt/b3d/container-agents->/var/lib/b3d
bind:/opt/b3d/tls->/etc/nginx/b3d-tls

=== 4. it really serves the fetched bundle ===
  /                     200  2762
  /bambustudio.wasm     200  64009438
  /bambustudio.js       200  1204282
  /b3d-login-bridge.js  200  5671
  bridge injected: 1

=== 5. login callback works in this mode too ===
{"response":{"base_url":"http://127.0.0.1:13618"}}

=== 6. entrypoint ===
[b3d] fetching site bundle from B3D_SITE_URL
[b3d] site bundle unpacked: bambustudio.data bambustudio.js bambustudio.wasm index.html ...
[b3d] login bridge refreshed from image
[b3d] starting agentd -> ready -> gateway -> login -> nginx
```

So when the Release lands, the only change is the URL. Nothing about the deploy
path is untested.

## Why this mattered

Until now every "it works" referred to a container that had `/opt/b3d/www`
bind-mounted from the host. The moment the site came from a Release instead, that
assumption would have been untested. Proving it separately de-risks the final
swap to a single variable.

## Objective status

| Requirement | Status | Evidence |
|---|---|---|
| web BambuStudio on 211 | done | `https://192.168.100.211:8140/` |
| official source transpiled | done | wasm GUI, 37 canvases |
| official closed plugin (server) | done | 10 commands, plugin's own replies |
| multi-account isolation | done | separate process/dir/log per session |
| low memory | done | ~7 MB PSS/session, idle reaped |
| CI -> Docker image | done | push -> ghcr -> pull -> run -> browser |
| mount-free delivery | **done** | this milestone |
| **GUI drives the cloud path** | waiting | needs the patched wasm from CI |

The only thing between the current state and a complete delivery is the artefact
that run `47698062110` is building.

## Next
Build -> Package -> Publish Release -> `switch-to-release.sh`
(acceptance READY -> boot on 8142 -> verify -> replace production).

## Blocked
Human sign-in; the sign-in page is behind Cloudflare (documented).
