# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 03:10 CST

## MILESTONE: official BambuStudio GUI runs in a browser on 211

Real Chrome 158, headless, no VNC, no streaming:

```
goto https://192.168.100.211:8100/
t=2s  {"n":2,"vis":"block"}          <- canvas visible
FINAL {"n":37,"t":"未命名"}
READY=yes
```

Screenshot `b3dshot/slicer-settled.png`: the actual BambuStudio chrome — 文件 / 准备 /
预览 / 设备 tabs, 校准 button, 配置向导 dialog. Chinese UI, 37 canvases.

## The blocker that cost the most, and its root cause

```
DataCloneError: Failed to execute 'postMessage' on 'Worker':
SharedArrayBuffer transfer requires self.crossOriginIsolated.
```

Chased through: COOP/COEP headers present on every MIME type -> still false ->
wrote `t-isolation.html` to probe directly ->
**`page.crossOriginIsolated=false` over http, `true` over https, same headers.**

**Root cause: `crossOriginIsolated` only exists in a SECURE CONTEXT. `http://<lan-ip>`
is not one.** No header combination can fix plain HTTP. HTTPS is mandatory.

Verified after TLS:
```
page.crossOriginIsolated=true
blobWorker={"coi":true,...}
blobSabTransfer=OK
```

## Live deployment on 192.168.100.211

| Item | Value |
|---|---|
| URL | `https://192.168.100.211:8100/` |
| Plain-http redirect | `http://192.168.100.211:8101/` -> 301 |
| Cert | self-signed, SAN `IP:192.168.100.211`, 10 years, `/etc/nginx/b3d-tls/` |
| Bundle | `/opt/b3d/www` — 432 MB (wasm 64 MB, data 387 MB, js 1.2 MB) |
| Headers | COOP same-origin, COEP require-corp, CORP cross-origin on every route |
| plugin | `/opt/b3d/plugin/*.so` + `resources/cert/` |
| agentd | `/opt/b3dgoal/src/agentd/agentd` — socket `/run/b3d/agentd.sock` |

## Newest evidence (wizard run, full console captured)

The GUI is not merely rendering, it is running the app: presets loaded and selected.
```
[Preset.cpp:3091] [default-preset] machine selects the built-in default preset
  "Default Printer": ... (64 compatible, 0 visible)
[Preset.cpp:3091] filament ... (0 compatible, 2247 visible)
```
265 process presets and 2247 filament presets are present and being resolved.

What still shows "Downloading..." is the StatusPanel preset *sync*, and the exact
source is now located: `StatusPanel.cpp:5385/5394` set that text while the
system-preset sync runs. The sync is gated by
`app_config->get("sync_system_preset") == "true"` (`GUI_App.cpp:1548`), which is
on by default — so the app tries to reach Bambu's server before finishing first
paint.

Three concrete defects found in the same run:

| Signal | Meaning |
|---|---|
| `ServiceWorker 404 wxwebview-sw.js` | **fixed** — the file was never copied; now served 200 |
| `HandleStudio is not defined` | the wxWebView login page bridge is missing; the left pane posts login JSON to `window.postMessage` and nothing handles it |
| `report consent failed http_code=0, Couldn't connect to server` | the page has no route to Bambu's API at all + the LAN-only stub has no cloud symbols (`can not find function bambu_network_connect_server` x ~20) |

## Still open

1. First-run wizard is stuck on "Downloading..." — it fetches presets from the
   internet. Next: verify that download path from the browser, or pre-seed the
   profile bundle so the wizard has nothing to fetch.
2. Cloud login: agentd's ticket chain exists but only real tickets can prove it.
   Wire browser -> agentd (`ticket_login`) so a real login flows through.
3. wasm bridge: the page still uses the LAN-only stub, so no cloud symbols at all
   (`can not find function bambu_network_connect_server` x ~20 in console).
4. GitHub Actions producing the docker image.

## Roadmap
1. [x] Official plugin located + downloaded
2. [x] Headless load + fork/COW per-user isolation (+2.6 MB each)
3. [x] agentd daemon, official init order, ticket chain
4. [x] **GUI running in a real browser on 211 over HTTPS**
5. [ ] First-run wizard unblocked (profiles)
6. [ ] wasm -> agentd bridge, real cloud login
7. [ ] GitHub Actions: wasm build + docker image
8. [ ] Final verification
