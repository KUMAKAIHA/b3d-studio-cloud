# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 10:55 CST

## MILESTONE 106: CI now checks what the outage taught me to check

### What the smoke test used to do

```
docker run the new image
curl /healthz until 200
curl /healthz again
```

`/healthz` returning 200 proves nginx started. It proved nothing when the container was
crash-looping on an invalid directive — the loop succeeded during the gaps and looked
green. It also proves nothing about agentd, which comes up afterwards.

### What it does now

```sh
docker exec b3d nginx -t                    # the config is valid
for 20s: state must stay "running"          # no crash loop
for / /bambustudio.wasm /cloud-login/status # real endpoints, must be 200
```

Three checks, each aimed at a failure that actually happened here.

### And no auto-deploy exists, verified

Asked whether CI could ever touch production:

```
auto-deploy in workflows   none (the docker run is a local smoke test on a sha tag)
watchtower / auto-updater  none
host cron pulling images   only an unrelated xiaoya restart
```

So a failed build cannot take the site down, and a passing build does not silently
replace it either. Deployment stays an explicit, gated action.

### A misfiling, caught by using the tool

`check-build-sync.sh` was not in `deploy/` — the milestone 89 clean-up moved it to
`deploy/dev/` because it looked like a probe. It is not: it is run every time a bundle
is awaited. Moved back; `bash -n` clean and it reports correctly:

```
== wasm bundle ==
   SYNC: HEAD is ahead, but nothing in that range affects this artefact
== docker image ==
   SYNC: building the current commit
```

The way it surfaced is worth noting: I tried to use it and it was not there.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, healthy |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done; smoke test now catches what bit me |
| mount-free delivery | done |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm Build running ~47 min |

## Next Action
Wait for the wasm Release. Do not touch wasm-bridge/ or wasm.yml until then.

## BLOCKED
Real account sign-in; one human file-pick for slicing.