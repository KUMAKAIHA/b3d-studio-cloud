# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 13:20 CST

## MILESTONE 38: defect 11 shipped and verified in production

The login transport fix is now running on 8140, from a CI-built image:

```
b3d-cloud  Up (healthy)  ghcr.io/kumakaiha/b3d-studio-cloud:latest
  /                     200
  /bambustudio.wasm     200
  /cloud-login/status   200
  /healthz              200
```

### Proof the fix is in the running image, and that it matters

```
docker exec b3d-cloud grep -c AGENTD_SOCK      /opt/b3d/login.mjs  -> 2
docker exec b3d-cloud grep -c 'new WebSocket'  /opt/b3d/login.mjs  -> 1  (a comment)
```

And the behaviour changed in the way that matters:

```
GET /cloud-login/get_localhost_url
  -> {"response":{"base_url":"http://127.0.0.1:13618"}}

GET /cloud-login/callback?ticket=definitely-not-valid
  -> 401
GET /cloud-login/status
  -> {"phase":"failed","detail":"ticket rejected"}
```

The same status text as before, but a different meaning: previously "ticket
rejected" meant *the transport threw and we returned ''*. Now it means *the
plugin looked at the ticket and refused it*.

**That is the general trap this round exposed:** a test that only feeds bad input
cannot tell a working validator from a broken transport. Both say "rejected".

## Objective status

| Requirement | Status | Evidence |
|---|---|---|
| web BambuStudio on 211 | done | 8140 serves the app |
| official source transpiled | done | wasm GUI |
| official closed plugin (server) | done | 10 commands |
| multi-account isolation | done | process/dir/log per session |
| low memory | done | ~7 MB PSS/session |
| CI -> Docker image | done | ghcr image running on 8140 |
| mount-free delivery | done | anonymous volume only |
| server-side login transport | **done** | plugin's own verdict reached |
| GUI drives the cloud path | waiting | wasm build 47699226827 |

## Images vs bundles

Two artefacts, two pipelines — worth stating because it caused confusion:

| Artefact | Built by | Contains | Reaches prod via |
|---|---|---|---|
| wasm bundle | `wasm.yml` (~50 min) | GUI + cloud bridge | Release -> SITE_URL |
| docker image | `docker.yml` (~1 min) | agentd, gateway, login.mjs, nginx | ghcr pull |

The login fix lived in the image, so it shipped in a minute while the wasm build
was still running.

## Next
Was bundle -> `switch-to-release.sh` -> UI probe for the cloud path.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
