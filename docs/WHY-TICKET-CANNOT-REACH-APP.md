# Why the ticket cannot be delivered: the door was never built

Five rounds went into "the bridge posts the message but the app does not react". Here
is the whole chain, with the line that ends it.

## What the app registers

`WebUserLoginDialog.cpp`:

```cpp
82    TargetUrl = host_url + "/sign-in";              // bambulab.cn/sign-in
99    m_browser = WebView::CreateWebView(this, TargetUrl);
121   Bind(wxEVT_WEBVIEW_SCRIPT_MESSAGE_RECEIVED, &ZUserLogin::OnScriptMessage, this, m_browser->GetId());
```

`ZUserLogin::OnScriptMessage` is the function that handles `user_ticket_login` and
`get_localhost_url`. It is bound to **one specific webview** — the one that loads
Bambu's sign-in page.

`WebViewPanel::ResolveWebRequestSource` (a different panel) resolves senders by
`evt.GetId()` against its own browsers and blocks anything else:

```cpp
BOOST_LOG_TRIVIAL(warning) << "OnScriptMessage: blocked command from unknown webview";
return false;
```

## What that means in a browser

`m_browser` is created with a cross-origin URL. `webview_wasm.cpp` says plainly what
the port does with those:

```
a page of another site (http/https outside the page's origin) opens in a new browser
tab instead ... The new tab cannot reach back (noopener).
```

So in this build:

| Piece | State |
|---|---|
| `m_browser` exists as a frame | yes, but stays on `about:blank` |
| Bambu's sign-in page loads inside it | **no — it opens in a new tab** |
| that tab can post `user_ticket_login` back | **no — noopener** |
| the handler at line 121 ever fires | **only if something posts on that frame** |

## The measured attempts, and why each could not work

| Attempt | Result | Why |
|---|---|---|
| `window.postMessage` from the main page | nothing | main page has no `wx` |
| `window.wx.postMessage` from the main page | nothing | `window.wx` is undefined there (measured: `hasWx: "undefined"`) |
| `wx.postMessage` inside each visible frame | 3 of 3 returned "sent", app saw none | frames are not `m_browser`; `ResolveWebRequestSource` resolved them to Unknown |

The third attempt is the informative one: messages left the page successfully and were
dropped at the app's source check, because the only webview that accepts them is one
whose page can never load here.

## So the conclusion from LOGIN-LIMIT.md stands, now with the mechanism

The in-app login dialog cannot complete **not because a message is misrouted, but
because the only listener is bound to a webview that cannot hold the page**. Three
alternative paths were documented earlier and remain the valid ones:

1. reuse a desktop sign-in directory (`B3D_AGENT_SEED`) — implemented and deployed;
2. hand a ticket back through our own callback, then call agentd directly;
3. paste a ticket into `b3dCloudLogin`, which now posts on the right channel *and* falls
   back to agentd if the app ignores it.

## What should change in the bridge

`b3dCloudLogin` currently posts to the app and waits for the plugin to confirm. Since the
app cannot receive, it should **call agentd's `ticket_login` directly** and report the
plugin's answer — the path that actually works, rather than one that cannot.