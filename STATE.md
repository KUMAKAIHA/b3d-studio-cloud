# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 20:05 CST

## MILESTONE 136: the whole UI path is now one repeatable script

`deploy/e2e-ui.mjs` takes a clean browser to a sliced plate:

```
navigate https://192.168.100.211:8140/
welcome -> ok
region  -> ok
next    -> ok
agree   -> ok
printer -> ok
finish  -> ok
memfs bytes 1309
new project  {"sent":true,"frame":1}
open model   {"sent":true,"frame":1}
state {"canvases":36}
shot e2e.png
```

and the screenshot is the same sliced result: **152 layers, 1.22 m, 3.69 g, 10m37s**.

The difference from previous rounds is that this is one command, not a sequence of
rounds. Every step in it was discovered by measurement, and each carries a comment naming
the C++ line it corresponds to, so an upstream change can be traced rather than
re-discovered.

### What it is for

When the patched bundle lands, the question becomes "does the app still do all of this?"
That is now a single run with a screenshot, not a fresh investigation.

### The console errors are known noise

```
151 errors, first: ../owx/src/wasm/bitmap.cpp(784):
  assert "Assert failure" failed in GetPalette(): GetPalette is not implemented
```

wx calls an unimplemented palette API on wasm; the app draws correctly regardless. Noted
so a future run does not treat 151 errors as a regression.

### The sequence, and where each piece came from

| Step | Mechanism | Source |
|---|---|---|
| wizard clicks | `d.querySelector(<class>).click()` inside a wxWebView frame | the frames are DOM |
| model into the app | `FS.writeFile` to `/home/web_user/Uploads` | `wxWASM_UPLOAD_DIR`, `page-bridge-web.js:514` |
| new project | `{command:"homepage_newproject"}` | `GUI_App.cpp:5689` |
| load model | `{command:"homepage_open_recentfile", data:{path}}` | `GUI_App.cpp:5717` |
| slice | mouse event at the button | canvas-drawn, no DOM node |

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| full GUI, native HTML | wizard, plater, preview |
| slicing works | 152 layers, 1.22 m, 10m37s |
| **end-to-end UI script** | **runs clean, reproducible** |
| official closed plugin (server) | done, ticket callback verified |
| multi-account isolation | measured |
| low memory | 64.4 MiB idle |
| CI -> wasm bundle | run 47714180209 in progress (~53 min) |
| **GUI drives the cloud path** | waiting on the bundle |

## Next Action
Wait for the bundle; then switch, accept, and re-run e2e-ui.mjs against it.

## BLOCKED
A real ticket or a real account for sign-in.