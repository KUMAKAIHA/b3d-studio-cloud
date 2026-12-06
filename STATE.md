# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 03:30 CST

## Where the project actually stands

Working and verified on 192.168.100.211:

| Layer | State | Evidence |
|---|---|---|
| BambuStudio GUI in a browser | **working** | real Chrome 158, 37 canvases, title 未命名, Chinese tabs 文件/准备/预览/设备 |
| HTTPS + cross-origin isolation | **working** | `crossOriginIsolated=true`, `blobSabTransfer=OK` |
| Official plugin headless | **working** | `version 02.09.02.50`, fork/COW +2.6 MB/user |
| agentd + gateway services | **working** | both `active`, 4/4 replies over wss from inside the page |
| wasm -> cloud bridge | **blocked** | see below |

## The one remaining architectural blocker

The wasm build's export list is fixed and does **not** include my bridge symbols
(`b3d_cloud_*`). From the failed link line:

```
--export=b3d_lan_incoming --export=b3d_lan_camera_frame --export=b3d_lan_camera_size
--export=b3d_door_call --export=b3d_door_now --export=malloc --export=free ...
```

Only `b3d_lan_incoming` is reachable from JS. My added cloud functions are compiled
into `libslic3r_gui.a` but invisible to the page. So the stub patch alone cannot
finish the job: **the export list must be regenerated**, which means the link must
succeed, which means the sysroot libpng must be rebuilt with atomics.

### Exact link failure

```
wasm-ld: error: --shared-memory is disallowed by png.c.o because it was not
        compiled with 'atomics' or 'bulk-memory' features.
wasm-ld: error: libpng-mt-legacysjlj.a(png.c.o): undefined symbol: emscripten_longjmp
```

I aliased `libpng.a` to the `-mt-legacysjlj` name, but the plain build is not the
pthread build, so the alias is not equivalent. Must be produced properly:
`embuilder` with the pthread feature set, in the same container run as the link.

## Ruled out by experiment (do not retry these)
- `ninja` directly: reconfigures CMake -> fails on `PNG::PNG` imported target.
- Aliasing `libpng.a` to variant names: wrong feature set, wasm-ld rejects it.
- Building sysroot libs in one container run, linking in another: the sysroot is in
  the container's writable layer and disappears.
- `bambu-api` proxy with a plain prefix: loses to the `\.(js|data)$` regex.

## Next Action
Run ONE container that: builds libpng+zlib **with pthread/atomics** via
`embuilder`, verifies `wasm-ld` accepts them, then relinks `bambustudio.html`.
On success, redeploy and re-verify in-page.

## Roadmap
1. [x] Official plugin located + downloaded
2. [x] Headless load + fork/COW per-user isolation
3. [x] agentd daemon, official init order, ticket chain
4. [x] GUI live in a real browser on 211 over HTTPS
5. [x] gateway + agentd services live, wss verified in-page
6. [x] wasm stub patched to forward cloud symbols (source ready, in repo)
7. [ ] **relink with atomics-enabled sysroot libs, then redeploy**
8. [ ] GitHub Actions docker image
