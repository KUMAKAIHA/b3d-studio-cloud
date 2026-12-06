# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-07 14:10 CST

## MILESTONE 41: regression check — the bridge does not disturb the GUI

After several rounds of editing the login bridge and the image, the useful
question is not "did the new thing work" but "is the old thing still working".

Real Chrome against production (8140), ten cloud commands driven from the page:

```json
{"version":"02.09.02.50","host":"https://bambulab.cn","is_login":"0",
 "server_conn":"0","connect_server":"-2",
 "login_cmd":"LOGIN_CMD_CRASHED:plugin segfaulted (not signed in)",
 "logout_cmd":"{...studio_useroffline...}","print_info":"-11  0",
 "bind_ticket":"-1","discovery":"1"}
```

Identical to the pre-change baseline, including `bind_ticket: -1` (the value that
proves the dlsym fix is still in place). The bridge writes nothing to the DOM, so
the wasm canvas stack is untouched.

## The webview, confirmed to be a real DOM overlay

```cpp
bool wxWebViewWasm::Create(...)
{
    wxControl::Create(parent, id, pos, size, style | wxBORDER_NONE, ...);
    wxTopLevelWindow *tlw = wxDynamicCast(wxGetTopLevelParent(this), wxTopLevelWindow);
    wxCHECK_MSG(tlw, false, "wxWebView needs a top-level parent");
    wxpage_wv_create(m_elementId, tlw->GetCSSId());
    ...
}
```

It mounts into the top-level window's CSS element — a real iframe layer over the
app, not a pretend widget. Combined with the earlier checks (nested modal loops
supported, 310-line backend, `ZUserLogin` instantiated at `GUI_App.cpp:4827`), the
official login dialog has everything it needs in this build.

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | done, and re-verified after changes |
| official source transpiled | done |
| official closed plugin (server) | done, 10 commands, values unchanged |
| multi-account isolation | done |
| low memory | done |
| CI -> Docker image | done |
| mount-free delivery | done |
| login transport + state | done, deployed |
| login dialog viability | checked: modal + webview + instantiation all present |
| GUI drives the cloud path | waiting on the wasm bundle |

## Build

```
47699226827 @ 14fc2a0
  Overlay our wasm patches  success
  Build                     running (~8 min at last check)
```

## Next
Bundle -> `switch-to-release.sh` -> UI probe. The specific thing to look for:
whether the `can not find function bambu_network_*` lines disappear, which only
happens once the app's own NetworkAgent resolves the cloud symbols from the patched
stub.

## Blocked
Human sign-in; sign-in page behind Cloudflare.
