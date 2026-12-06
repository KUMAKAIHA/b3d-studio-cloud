# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 17:35 CST

## MILESTONE 55: disk brought back down, with a real rollback point

```
before:  42G used / 12G free / 78%
after:   41G used / 13G free / 78%
```

Removed 4 superseded copies (~570 MB) and kept exactly one:

```
removed /opt/b3d/site-cache   160M
removed /opt/b3d/site-serve   160M
removed /tmp/r.tgz             91M
removed /tmp/site.tar.gz      160M
wrote   /opt/b3d/rollback/site.tar.gz   250M   <- current site, for rollback
```

The cleanup was verified not to touch the running deployment:

```
/                      200
/favicon.ico           200
/bambustudio.wasm      200
/cloud-login/status    200
/healthz               200
resources web pages:   16
```

### Why one rollback bundle instead of four "copies"

Each manual transfer in earlier rounds left a tarball behind. Once a newer one
exists the older ones are not rollback points — they are just disk on a partition
that reached 78%. One named `rollback/site.tar.gz` is honest: it is what you would
restore, and nothing else pretends to be.

## Objective status

| Requirement | Status | Evidence |
|---|---|---|
| web BambuStudio on 211 | done | 5/5 endpoints 200, 16 pages |
| official source transpiled | done | wasm GUI |
| official closed plugin (server) | done | 10 commands |
| multi-account isolation | done | per process/dir/log |
| low memory | done | measured end to end |
| CI -> Docker image | done | ghcr image live |
| mount-free delivery | done | anonymous volume |
| login | documented, 3 paths | A recommended |
| **GUI drives the cloud path** | **the one open item** | run 47701277429 |

## Build

```
47701277429 @ bf1de89
  Overlay our wasm patches  success
  Build                     running (~11 min)
```

## Next
Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## Blocked
Human sign-in.
