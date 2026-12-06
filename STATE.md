# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 06:45 CST

## MILESTONE 95: the delivery was accepted against its own README

A README nobody executed is fiction, so I walked it as a newcomer would:

```
=== 1. files the README claims ===
  PASS  README.md  docker-compose.yml  Dockerfile  STATE.md
  PASS  docs/ARCHITECTURE.md  docs/CAPABILITIES.md  docs/HOW-TO-SIGN-IN.md
  PASS  docs/LOGIN-LIMIT.md  docs/TLS.md  docs/DEFECTS.md

=== 2. the docker run example names real flags ===
  PASS  --name b3d-cloud   -p 8140:8100   /opt/b3d/www
  PASS  /var/lib/b3d       /etc/nginx/b3d-tls   B3D_HOST

=== 4. the live deployment matches the documented ports ===
  8140 /         -> 200
  8140 healthz   -> 200
  8141 redirect  -> 301

=== 5. every doc the README links ===
  docs/ARCHITECTURE.md  docs/BRIDGE-CONTRACT.md  docs/HOW-TO-SIGN-IN.md
  docs/LOGIN-LIMIT.md   docs/TLS.md            all present

RESULT: 16 passed, 0 failed
```

So the documentation is executable, not aspirational: the paths it names exist, the
run command it shows uses flags that match the image, and the ports it documents are
the ports that answer.

## The repository, as a deliverable

| | |
|---|---|
| files tracked | 270 |
| repo size | 2.5 MB (working tree), 4.6 MB (.git) |
| delivery scripts in `deploy/` | 18 (was 134; 152 probes moved to `deploy/dev/`) |
| docs | 16 files plus four screenshots |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done, interactive, wizard completes |
| official source transpiled | done |
| official closed plugin (server) | done, 10 core commands |
| multi-account isolation | done, deployed, verified with live sessions |
| low memory | done — 30 connections left it at 71.71 MiB |
| CI -> Docker image | done, auto-built, self-pruning deploys |
| mount-free delivery | done, rehearsed |
| documentation | done and executed (16/16) |
| login | flow reaches the printer step; ticket message verified |
| **GUI drives the cloud path** | wasm run 47706049726 @ 97713d0 |

## Next Action
Wasm Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## BLOCKED
Real account sign-in, and one human file-pick to exercise slicing.