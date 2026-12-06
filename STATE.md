# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 09:15 CST

## MILESTONE 101: I took production down with an nginx condition that does not exist

I wrote this into the health endpoint:

```nginx
if (!-S /run/b3d/agentd.sock) { return 503 "agentd not ready\n"; }
```

**nginx has no `-S` test.** It refused to start:

```
[emerg] invalid condition "!-S" in /etc/nginx/sites-enabled/b3d:72
[b3d] a daemon exited; shutting down
```

The container entered a restart loop. Production was down for several minutes.

### Why the earlier check did not catch it

`nginx -t` inside the **fresh image** failed — but on a *different* error (missing
certificate, because the cert lives on a mount not present in that `docker run`), so I
read it as "test cannot run here" and moved on. That was the moment to stop. A config
test that fails for any reason is not a config test that passed.

### Recovery

1. reverted the config and pushed;
2. rebuilt from the previous good image with `docker run`;
3. verified: `Up (healthy)`, `nginx -t` successful, six paths 200, cloud answers
   `version -> 02.09.02.50`.

### What the health endpoint is now, deliberately

```nginx
location = /healthz {
    access_log off;
    add_header Content-Type text/plain;
    return 200 "ok\n";
}
```

Plain 200, with the reason in the comments: probing the backend from nginx needs a
`proxy_pass` to something that can fail, which is more machinery than this earns. The
container healthcheck means "the web server is up"; application readiness is what
`session ready (server_connected=...)` in the agentd log reports.

## Defect count: 32 — and two of them are mine from the last three rounds

| round | my error | effect |
|---|---|---|
| 98 | blocking 10 s poll before the read loop | every session dead for 10 s |
| 101 | `if (!-S ...)` in nginx | nginx would not start; production down |

Both came from reaching for a cleverer mechanism than the problem justified. The
original symptom these were meant to fix: one empty answer on the first call after a
restart.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | **restored and verified healthy** |
| official source transpiled | done |
| official closed plugin (server) | done, `version -> 02.09.02.50` |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
Leave production on the verified-good image. Deploy only after `nginx -t` passes in a
mount-correct environment, or after the container reports healthy post-deploy.

## BLOCKED
Real account sign-in; one human file-pick for slicing.