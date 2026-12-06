# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 05:30 CST

## MILESTONE 13: multi-account isolation verified, zombie bug fixed

### Isolation measured, not claimed

Two concurrent websocket sessions against the live gateway:

```
agentd processes during: 8  (6 before)
  1121112  parent
  1142274  child for session A   rss 55588 KB
  1142276  child for session B   rss 55576 KB
per-session config dirs:
  /var/lib/b3d/agents/s000001 .. s000005
```

Each session gets its own forked process, its own agent, its own config dir, and
its own ~55 MB footprint of which only ~2.6 MB is private (the rest is the shared
plugin image). No session can see another's user: they are different processes.

### Real bug found by that test: children were never reaped

The reaper thread was:

```cpp
std::thread([] {
    for (;;) { int st; pid_t p = waitpid(-1, &st, 0); if (p < 0) break; }
}).detach();
```

`waitpid(-1, ..., 0)` blocks with no children, gets `-1/EINTR`, and the loop
**exits**. Every session child after that became a zombie — observed three
`[agentd] <defunct>` entries.

Fix:

```cpp
pthread_sigmask(SIG_BLOCK, &chld_set, nullptr);   // own SIGCHLD exclusively
std::thread([chld_set] {
    sigwait(&set, &sig);                          // sleep until a child changes
    waitpid(-1, &st, WNOHANG);                    // drain all of them
}).detach();
```

Verified after the fix:

```
4 sequential sessions -> zombie children: 0
inside the container after 4 sessions -> zombies: 0
```

### Shipped through CI

```
push e25861c -> docker.yml success -> pull sha256:66969245... -> redeployed
push 3db033a -> docker.yml success -> pull sha256:6daa92a7... -> redeployed
```

Latest container probes:

```
  healthz   200
  index     200
  wasm      200
  login     200      <- /cloud-login/status, now baked into the image
  zombie children: 0
```

Entrypoint log confirms all four daemons:

```
[b3d] plugin: 5 shared objects
[b3d] starting agentd
[b3d] agentd ready
[b3d] starting gateway
[b3d] starting login callback server
[b3d] starting nginx
```

## Next
1. wasm.yml (still building) publishes `site.tar.gz` -> point the container at it.
2. A human runs `b3dLogin()` with a real account.

## Blocked
Human sign-in. Everything up to and including the ticket exchange is proven.

## Roadmap
1. [x] Official plugin + headless load
2. [x] fork/COW per-user isolation — **measured with concurrent sessions**
3. [x] agentd + official init order
4. [x] GUI live in a real browser over HTTPS
5. [x] gateway + agentd services
6. [x] browser -> wss -> plugin
7. [x] login bridge + server-side callback
8. [x] Docker image, CI proven
9. [x] login flow proven with a bad ticket (401)
10. [x] **zombie reaper fixed and shipped**
11. [ ] wasm.yml publishes the bundle
12. [ ] human sign-in
