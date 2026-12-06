# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 06:00 CST

## MILESTONE 14: "low memory" is now measured and bounded

### Per-session cost, by PSS not RSS

RSS double-counts the shared 64 MB plugin image, so it looks like 54 MB per
session. PSS charges shared pages once:

```
pid=16   rss=52884KB  pss=5913KB     parent
pid=78   rss=54800KB  pss=7079KB     session child
pid=135  rss=54796KB  pss=7074KB
pid=184  rss=54856KB  pss=7075KB
pid=233  rss=54800KB  pss=7078KB
```

**A session costs ~7 MB of real memory**, not 54 MB. Container baseline 65 MB.

### Second real bug found by measuring: idle sessions never exited

Four sessions opened, then closed, left ten agentd processes alive. The read loop
was a blocking `read()`, so a child whose client had gone sat forever.

Fix — poll with a deadline:

```cpp
struct pollfd pf{ fd, POLLIN, 0 };
if (poll(&pf, 1, 1000) == 0) {
    g_idle_ms += 1000;
    if (g_idle_ms >= kIdleTimeoutMs) break;   // 120 s
    continue;
}
```

Verified locally (`IDLE-REAP-OK`, zombies 0) and in production:

```
before=1   after=1   mem=65.05MiB / 11.67GiB
```

Back to baseline. Memory is now bounded by *concurrent* users, not by how many
ever visited.

### Third fix: the CI was building the wrong bundle

`wasm.yml` checked out only `boolean3d/slicers.wasm`, so its output had **no
cloud bridge** — the stub it builds leaves every `bambu_network_*` cloud symbol
unset, which is the exact gap this project exists to close. It now checks out
this repo too and overlays `wasm-bridge/lan_printer_agent.cpp` and
`wasm-bridge/b3d-cloud.js` before building, and ships the login bridge in the
bundle.

### Disk

211 was at 76%. Removing the superseded local image, dangling layers and build
cache freed ~1.3 GB -> 74%. The container stayed healthy through it.

## Live

```
ghcr.io/kumakaiha/b3d-studio-cloud:latest  digest 451c2ef0...
b3d-cloud  Up (healthy)
healthz 200 / index 200 / wasm 200 / login 200 / zombies 0
daemons: agentd, gateway, login callback, nginx
```

## Next
wasm.yml is building the patched bundle. When `site.tar.gz` lands, point the
container at the Release and the last manual step is gone.

## Blocked
Human sign-in for the final authentication exchange.

## Roadmap
1. [x] Official plugin + headless load
2. [x] fork/COW isolation — measured, ~7 MB PSS per session
3. [x] agentd + official init order
4. [x] GUI live in a real browser over HTTPS
5. [x] gateway + agentd + login services
6. [x] browser -> wss -> plugin
7. [x] login flow proven with a bad ticket (401)
8. [x] Docker image + CI proven
9. [x] **idle reaping: memory bounded, verified in production**
10. [x] CI builds the patched bundle, not the stub-only one
11. [ ] wasm.yml completes -> container uses the Release
12. [ ] human sign-in
