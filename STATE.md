# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 18:05 CST

## MILESTONE 57: the bundle server can no longer vanish

The switch design has the app container fetch its GUI from a URL at boot. That
makes the URL a production dependency, and it was being served by a
`python -m http.server` started over ssh — **which dies with the session**. It had
already disappeared between rounds; a container restart at that moment would have
been an outage with no obvious cause.

Replaced with a container that comes back with docker:

```
b3d-bundles  Up  0.0.0.0:8903->80/tcp   restart=unless-stopped
  published: current.tar.gz  200  261833437
```

`deploy/bundle-server.sh start|stop|status` manages it; the switch script calls
`start` and copies the accepted bundle to `current.tar.gz` before pointing the
container at that URL.

## What the switch script now guarantees

| Step | Guarantee |
|---|---|
| 1 | refuses a bundle that fails acceptance (non-zero exit) |
| 2 | bundle actually reachable on :8903 before anything else happens |
| 3 | candidate runs on :8142 **while production still serves** |
| 4 | candidate must serve app + 13 pages + favicon, and 404 unknown paths |
| 5 | old container is parked, not deleted, until the candidate is proven |
| 6 | final verification on the real port |

Every failure path prints "production untouched".

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — 5/5 endpoints |
| official source transpiled | done |
| official closed plugin (server) | done — 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done, and the bundle URL is now durable |
| login | documented, 3 paths |
| **GUI drives the cloud path** | run 47701277429, ~13 min in |

## Next
On Release: `TAR=<asset> bash /opt/switch-to-release.sh`.

## Blocked
Human sign-in.
