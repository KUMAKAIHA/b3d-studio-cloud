# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 13:40 CST

## MILESTONE 39: defect 12 — a stale login state would have faked the answer

`b3dLogin()` polls `/cloud-login/status` every 2 s and acts on the first
non-idle phase. But the server kept the previous attempt's phase forever, so:

| Previous attempt | What a new login would have seen | Result |
|---|---|---|
| failed | `failed` on the first tick | aborts instantly, user sees "login failed" before signing in |
| signed_in | `signed_in` on the first tick | reports success before the user does anything |

Either way the poller would have reported something that had not happened. Fixed
by adding `/reset` and calling it before opening the popup.

Verified the state machine in the deployed container:

```
1. bad ticket        -> {"phase":"failed","detail":"ticket rejected"}
2. reset             -> {"ok":true}
   status            -> {"phase":"idle","detail":"","at":...}
3. second bad ticket -> {"phase":"failed","detail":"ticket rejected"}
4. reset             -> {"phase":"idle","detail":"","at":...}

probes: / 200   /bambustudio.wasm 200   /cloud-login/status 200   /healthz 200
```

## The pattern behind defects 11 and 12

Both are "the status said the right words for the wrong reason":

- 11: `ticket rejected` came from a throwing transport, not from the plugin
- 12: `failed` / `signed_in` could come from a previous session, not this one

A status string is only evidence if you can show **which code path produced it**.
That is why the reset test does four steps: it proves the state actually moves,
rather than reading a value that happened to be there.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| server-side login transport + state | done |
| GUI drives the cloud path | waiting on the wasm bundle |

## Two pipelines, again

```
docker.yml  ~1 min   agentd, gateway, login.mjs, nginx   -> ghcr -> deployed
wasm.yml    ~50 min  GUI + cloud bridge                  -> Release -> SITE_URL
```

Twelve defects so far: 5 build plumbing, 5 wasm/page integration, 2 server runtime.

## Next
Wasm bundle -> `switch-to-release.sh` -> UI probe.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
