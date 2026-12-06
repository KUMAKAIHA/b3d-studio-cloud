# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 08:10 CST

## MILESTONE 19: container-level isolation and restart resilience verified

### Restart resilience

```
started at: 2026-12-06T20:16:00Z
docker restart
healthy again after 2s
now started at: 2026-12-06T20:16:48Z
RESTART-OK
```

TLS survived the restart (mounted at `/etc/nginx/b3d-tls`): `server.crt`,
`server.key` dated from first boot.

### Isolation inside the container

```
agentd processes idle: 1
during 3 concurrent sessions: pid=14, pid=91 (separate processes)
session config dirs: s000005 .. s000008
after close: 1 process
```

Each session gets **its own config dir with its own BambuNetworkEngine.conf and
its own encrypted plugin log**:

```
/var/lib/b3d/agents/s000001/BambuNetworkEngine.conf
/var/lib/b3d/agents/s000001/log/log/debug_network_Sun_Dec_06_19_43_44.log.enc
/var/lib/b3d/agents/s000008/BambuNetworkEngine.conf
```

**About the identical config hashes** — all eight `BambuNetworkEngine.conf` files
hash to the same 32-byte value. That is correct and expected: the file holds
encrypted local state, and no session is signed in yet, so none has a token to
record. Isolation is established at the process level (separate address spaces,
separate directories); what differs between sessions appears once they log in
with different accounts. Claiming "the configs prove isolation" would be
overreach — the fork does.

### What is actually proven, and what is not

| Claim | Status |
|---|---|
| separate process per session | **measured** (distinct pids) |
| separate config dir per session | **measured** (s000001..s000008) |
| separate plugin log per session | **measured** |
| one account cannot read another's token | **structural** — different address spaces; no shared memory |
| different accounts produce different configs | **not yet** — needs a real sign-in |

## Outstanding
1. `wasm.yml` in Build (~25 min in). On success: `deploy-latest-release.sh`
   switches 8140 to a mount-free container.
2. One human sign-in.

## Blocked
Human sign-in.

## Roadmap
1. [x] plugin + headless load
2. [x] fork/COW isolation
3. [x] agentd + official init order
4. [x] GUI in a real browser over HTTPS
5. [x] gateway + agentd + login services
6. [x] ten cloud commands from the page
7. [x] login handshake as a webview host
8. [x] login flow (bad ticket -> 401)
9. [x] Docker + CI
10. [x] idle reaping
11. [x] zero-mount bootstrap
12. [x] bridge drift-proofed
13. [x] **container isolation + restart resilience**
14. [ ] wasm.yml publishes the Release
15. [ ] human sign-in
