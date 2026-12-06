# The script-message channel: who can talk to the app, and from where

This cost several rounds to understand, so it is written down with the evidence.

## The chain

```
page code           window.wx.postMessage(str)          (login/js/globalapi.js:276)
  |                 window.wx exists ONLY inside a wxWebView frame
  v
frame window        h.postMessage -> Module.wxwvPost(id, name, m)
  |                 (page-bridge-web.js:252-255, injected by wxwvBridge)
  v
Module              posts to the program thread
  |
  v
wxEVT_WEBVIEW_SCRIPT_MESSAGE_RECEIVED -> WebViewPanel::OnScriptMessage
  |                 (WebViewDialog.cpp:91)
  v
handle_script_message -> {command:"user_ticket_login"} -> TicketLoginTask
```

## Three facts that decide the design

1. **`window.wx` does not exist on the main page.** Measured: `hasWx: "undefined"`,
   `hasWxPost: false`. It is injected per frame by `wxwvBridge`, into the frame's own
   `window`.
2. **`Module.wxwvPost(viewId, name, message)` is callable from the main page** — it is
   defined on the Module the page shares with the port.
3. **`OnScriptMessage` filters by source.** `WebViewDialog.cpp:1947`:

```cpp
BOOST_LOG_TRIVIAL(warning) << "OnScriptMessage: blocked command from unknown webview";
return false;
```

   and it resolves the sender against `resources_dir()`, treating pages outside the
   resources tree as blocked.

## What that means

A main-page script (like `b3d-login-bridge.js`) **cannot deliver app commands by itself**.
It has no `wx`, and posting on `window.postMessage` reaches nothing. To deliver
`user_ticket_login` it must either:

| Route | How | Status |
|---|---|---|
| run inside the app frame | inject into the frame via `Module.wxwvPostRun` | not built |
| call `Module.wxwvPost(id, name, msg)` directly | needs the frame id and handler name | **to verify** |

The second is the most promising: `wxwvViews` is a Map on Module, so ids are enumerable,
and the handler name the app registers is the remaining unknown.

## What this explains about earlier results

| Round | Observation | Why |
|---|---|---|
| 124 | posting `user_ticket_login` produced no reaction | sent on `window.postMessage` |
| 124 | added `window.wx.postMessage` | `wx` is undefined on the main page, so it fell through |
| — | `get_localhost_url` "worked" | tested by curl against my own endpoint, not through the app |

The pattern is the same in all three: **the bridge was producing messages that never
entered the app's channel, while looking like it was working.**