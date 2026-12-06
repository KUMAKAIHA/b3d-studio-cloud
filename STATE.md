# STATE — 211 private web BambuStudio with official cloud plugin

Updated: 2026-12-08 15:45 CST

## MILESTONE 124: the bridge was talking on a channel the app does not listen to

A probe posted `user_ticket_login` from the page and the app did nothing — no error,
no log, no reaction. Reading where the app actually listens found this:

```
WebViewDialog.cpp:91   Bind(wxEVT_WEBVIEW_SCRIPT_MESSAGE_RECEIVED, &WebViewPanel::OnScriptMessage, ...)
login/js/globalapi.js:276   window.wx.postMessage(strMsg);
GUI_App.cpp:6026       handles {command:"user_ticket_login", data:{ticket}}
```

**The app listens on wxWebView's script-message channel, and pages send with
`window.wx.postMessage`.** My bridge used plain `window.postMessage` in all five places,
so nothing it produced was ever delivered.

This explains three earlier results that I had been treating as separate mysteries:

| Observation | Real cause |
|---|---|
| posting `user_ticket_login` produced no reaction | wrong channel |
| `studio_userlogin` never changed the UI | wrong channel |
| `get_localhost_url` "worked" | I was testing it from curl, against my own endpoint |

The third one is the same closed loop I wrote about in `LOGIN-CORRECTION.md`, still
sitting there in a different form.

### Fix

```js
function sendToApp(msg) {
    if (window.wx && typeof window.wx.postMessage === "function") {
        window.wx.postMessage(typeof msg === "string" ? msg : JSON.stringify(msg));
        return true;
    }
    try { window.postMessage(msg, "*"); } catch (e) {}   // harmless fallback
    return false;
}
```

Routed through it: `user_ticket_login`, `get_localhost_url` reply, `login_cmd`,
`studio_userlogin`. Left alone: the `b3dCloudEvent` broadcast at line 91, which is for
other page code, not the app.

## Defect count: 36

## Objective status

| Requirement | Status |
|---|---|
| web BambuStudio on 211 | deployed, stable |
| official source transpiled | done |
| official closed plugin (server) | done |
| multi-account isolation | done |
| low memory | 64.4 MiB idle |
| CI -> Docker image | green |
| page→app message channel | **fixed** — was wrong in all five places |
| CI -> wasm bundle | Build ~71 min |
| **GUI drives the cloud path** | waiting |

## Next Action
Deploy the image with the bridge fix, then re-run the login-entry probe: the app should
now react to `user_ticket_login` at all.

## BLOCKED
Real account sign-in; one human file-pick for slicing.