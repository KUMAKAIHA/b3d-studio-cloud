# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 20:30 CST

## MILESTONE 67: the new check cried wolf on its own commit

`check-build-sync.sh` compared the run sha with HEAD and listed changes under
`deploy/` as build-invalidating. The moment I committed the check itself — into
`deploy/` — it reported the running build as stale.

That is a check that would be ignored within a day. Narrowed to the paths that
actually enter the bundle:

```
git log <run_sha>..HEAD -- wasm-bridge/ .github/workflows/wasm.yml
```

and when that range is empty it says so instead of raising an alarm:

```
current HEAD: dcc7adba147f
latest wasm run: #47703574660  sha=17de565f3195  status=in_progress
HEAD is ahead of the build; checking whether it matters:
SYNC: the build predates ... but nothing in that range
      affects the bundle (no wasm-bridge/ or wasm.yml changes).
rc=0
```

Also fixed the two verdict lines contradicting each other — it printed "OUT OF SYNC"
and "SYNC" in the same run.

### The general form

A check whose false-positive rate is high enough gets ignored, and then it protects
nothing. The first version would have fired on every commit that touched a deploy
script — which is most of them. A gate has to be **narrow enough to be believed**.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done, 4 concurrent sessions |
| low memory | done, ~7 MB PSS |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| login | path A tooling verifies state |
| **GUI drives the cloud path** | run 47703574660 @ 17de565, in sync |

## Next
Run finishes -> Release -> `TAR=<asset> bash /opt/switch-to-release.sh` ->
`accept-b3dcloud.sh` must print READY.

## Blocked
Human sign-in.
