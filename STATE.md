# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 05:30 CST

## MILESTONE 93: found where automation stops — the native file picker

To exercise slicing I needed a model in the app. Read how the wasm port opens files:

```cpp
// owx/src/wasm/filedlg.cpp:56
char *picked = wxWasmPickFiles(AcceptFromWildcard(m_wildCard).utf8_str(),
                               HasFlag(wxFD_MULTIPLE), wxWASM_UPLOAD_DIR);
if (!picked) return wxID_CANCEL;
```

`wxWasmPickFiles` opens the **browser native file chooser**. No synthetic event can
put a file into it — the browser requires a genuine user gesture plus a real selection.

So there is a hard boundary:

| Step | Automatable |
|---|---|
| open the app, drive menus and dialogs | yes — done, six clicks |
| click 文件 → 打开, reach the picker | yes |
| choose a file in the picker | **no — needs a person** |
| slice, export G-code | yes, once a model is loaded |

I prepared the thing that makes the human step one click: a 20 mm cube is now served
at `/testmodel/cube20.stl` (1309 bytes, HTTP 200), so anyone testing can download it
and pick it immediately.

### Why this is worth recording rather than working around

I could have faked a model by calling internals. That would prove nothing about the
path a user takes, and it would hide the real question — whether the picker works at
all. **The honest statement is: the flow is automated up to the file chooser, and one
human click is needed from there.**

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — interactive, wizard completed |
| official source transpiled | done |
| official closed plugin (server) | done, 10 core commands |
| multi-account isolation | done, deployed |
| low memory | done, 66 MiB idle |
| CI -> Docker image | done |
| mount-free delivery | done, rehearsed |
| slice engine | present; a slice needs one human file-pick |
| login | flow reaches the printer step; app asks for cloud and fails on the stock stub |

## Next Action
Wasm Release -> `switch-to-release.sh` -> `accept-b3dcloud.sh` must print READY.

## BLOCKED
Two human steps, both one click: choosing a model file, and signing in with a real account.