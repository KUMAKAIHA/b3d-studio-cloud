# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 09:45 CST

## MILESTONE 102: the deploy now refuses to replace something that works

The outage in milestone 101 happened because the deploy script did this:

```sh
docker rm -f $NAME          # delete production
docker run ...              # then find out whether the new image works
```

It now validates first, with the mounts the container will really have:

```sh
1. nginx -t in the new image, with tls + agents mounts
   -> fail: print the error, say production is untouched, exit 5
2. boot it for real on port 8199 and wait for /healthz
   -> fail: print it, say production is untouched, exit 6
3. only then remove and replace
```

The mounts matter: a bare `docker run` without the tls mount reports a missing
certificate, which is what misled me last round.

### And the pre-flight immediately found a real problem

Testing it against the current images:

```
BAD   341d390b0f72     <- what :latest pointed at
GOOD  add2c0b80269     <- what production actually runs
GOOD  aae2c92d9464
GOOD  48dfbf66a2a3
```

**`:latest` was still the broken build.** Production was fine only because the
emergency restore had run an older image by id; nothing had fixed the tag. Anyone
running `docker pull ghcr.io/...:latest` would have got the image whose nginx refuses
to start.

Rebuilt on `2fa181b` (the revert plus the pre-flight), so `:latest` becomes good again.

### The state, stated plainly

| Thing | State |
|---|---|
| production | healthy, `Up`, `RestartCount=0`, running a GOOD image |
| `:latest` | was BAD, rebuilding now |
| deploy script | cannot delete production before the new image proves itself |
| `/healthz` | plain 200; application readiness is in the agentd log |

## Defect count: 33

Two of them were mine, and the second one shipped to a public tag. Both came from the
same habit: reaching for a mechanism more elaborate than the problem.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | restored, verified, stable |
| official source transpiled | done |
| official closed plugin (server) | done, `version -> 02.09.02.50` |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done; tag correctness now checked |
| mount-free delivery | done |
| documentation | accepted against itself, 16/16 |
| login | flow reaches the printer step |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
Wait for the rebuild, re-run the pre-flight to confirm `:latest` is GOOD, then deploy.

## BLOCKED
Real account sign-in; one human file-pick for slicing.