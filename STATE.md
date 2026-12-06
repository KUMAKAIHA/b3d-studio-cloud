# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 13:55 CST

## MILESTONE 40: is the official login dialog even possible in wasm?

After correcting *which* login path is real, the next honest question is whether
that path can work in a browser at all — a modal nested loop plus an embedded
webview are both non-obvious in single-threaded wasm. Checked each prerequisite in
the wx wasm port instead of assuming.

| Prerequisite | Evidence | Verdict |
|---|---|---|
| nested modal loops | `owx/src/wasm/evtloop.cpp:149`: "a modal loop nests like on the desktop. Each pass hands the thread back to the..." | supported by design |
| a webview backend | `owx/src/wasm/webview_wasm.cpp`, 310 lines, `wxIMPLEMENT_DYNAMIC_CLASS(wxWebViewWasm, wxWebView)` | real implementation, not a stub |
| the dialog is reached | `GUI_App.cpp:4827` `login_dlg = new ZUserLogin(); login_dlg->ShowModal();` | instantiated |

So the path is viable:

```
ShowUserLogin -> ZUserLogin (modal) -> wxWebViewWasm -> bambulab.cn/sign-in
  -> user signs in -> page posts user_login / user_ticket_login
  -> handle_script_message -> m_agent->change_user(...)
```

The last hop is the only one this project changed: `m_agent` is our stub, so
`change_user` forwards the ticket to agentd, which runs the real plugin.

### What is still unwatched, stated plainly

- I have not seen that dialog open in a browser; the bundle with the cloud bridge
  is still compiling.
- Cloudflare fronts `bambulab.cn/sign-in`; a normal browser usually clears it.
- The main-page `HandleStudio` I injected is a fallback for main-window messages;
  the real conversation happens inside the webview frame.

"I read the source and the pieces exist" is weaker than "I watched it work". Said
so in the doc rather than implying otherwise.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done — / and /healthz 200 |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| login transport + state | done and deployed |
| login dialog viability | **checked, viable by construction** |
| GUI drives the cloud path | waiting on the wasm bundle |

## Build

```
47699226827 @ 14fc2a0
  Overlay our wasm patches  success  20:43:18
  Build                     running  ~8 min in
```

## Next
Bundle -> `switch-to-release.sh` -> UI probe.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
