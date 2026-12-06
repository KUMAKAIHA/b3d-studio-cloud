# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 03:45 CST

## Working right now on https://192.168.100.211:8100/

| Layer | State | Evidence |
|---|---|---|
| BambuStudio GUI in a browser | **working** | real Chrome 158, 37 canvases, 中文 tabs |
| HTTPS + cross-origin isolation | **working** | `crossOriginIsolated=true` |
| Official plugin headless | **working** | `version 02.09.02.50` |
| fork/COW per-user isolation | **working** | own agent ptr, **+2.6 MB RSS each** |
| agentd + gateway services | **working** | both active, systemd enabled |
| browser -> wss -> plugin | **working** | 4/4 replies in-page |
| **login bridge in the page** | **working** | `HandleStudio` defined, `b3dCloudVersion()` = `02.09.02.50` |

## The no-rebuild win

The wasm export list is fixed and my C++ cloud symbols are not in it, so patching
the stub could never be enough without a successful relink. Instead:

```
<script src=b3d-login-bridge.js>   <- one tag, no rebuild
```

registers the `window.HandleStudio` the app was calling for (the source of
`HandleStudio is not defined`) and forwards login to `wss://<host>/cloud`.
Measured in the real page:

```
{"handleStudioDefined":true,
 "bridgeHelpers":["function","function","function"],
 "version":"02.09.02.50",
 "isLogin":false,
 "canvases":37}
```

`isLogin:false` is correct — nobody has signed in yet.

## Relink saga: what each attempt proved (do not repeat)

| Attempt | Result | Lesson |
|---|---|---|
| `ninja` target | reconfigures CMake | fails on `PNG::PNG` imported target |
| `embuilder build libpng` | complete APIs, no atomics | wasm-ld: "--shared-memory is disallowed" |
| compile 13 libpng files | atomics OK, missing APIs | needs `pngget.c` etc |
| compile all 16 files | atomics + APIs OK | then `emscripten_longjmp` undefined |
| `-DPNG_NO_SETJMP` | 0 refs in objects | still fails: emscripten regenerates the port archive at link time |
| `emar qc` to fix archive | members replaced | link still pulls the cache-built archive |

Conclusion: the sysroot port is rebuilt by em++ during the link, so hand-made
archives are discarded. A clean fix needs the full dependency rebuild
(`bash build.sh bambu`), not surgical relinking. That is what CI is for.

## Next Action
1. Wire the real Bambu web login into `b3d-login-bridge.js` (`b3dCloudLogin(ticket)`
   already exists and is tested to reach the plugin).
2. GitHub Actions: full `build.sh bambu` + docker image, so the relink problem
   disappears (clean sysroot, no surgery).
3. Deploy that image to 211.

## Roadmap
1. [x] Official plugin located + downloaded
2. [x] Headless load + fork/COW isolation
3. [x] agentd daemon + official init order
4. [x] GUI live in a real browser on 211 over HTTPS
5. [x] gateway + agentd as systemd services
6. [x] browser -> wss -> plugin verified in-page
7. [x] **login bridge in the page, no rebuild** (HandleStudio + cloud helpers)
8. [ ] real ticket login end-to-end
9. [ ] GitHub Actions docker image
